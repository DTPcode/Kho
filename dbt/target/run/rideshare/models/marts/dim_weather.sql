
  
    

    create or replace table `warehouse-490402`.`dbt_dev_marts`.`dim_weather`
      
    
    

    
    OPTIONS()
    as (
      -- Dimension thời tiết: phân loại theo tóm tắt, nhiệt độ (°C), mưa và suy luận tuyết.
-- Output: weather_key, summary_short, temperature_band, rain_intensity_level,
--         wind_severity (constant Unknown vì không load gió), is_snowing, weather_severity.

WITH distinct_weather AS (
    -- Lấy duy nhất các tổ hợp cần thiết từ staging
    SELECT DISTINCT
        short_summary,
        long_summary,
        icon,
        temperature_c,
        precip_intensity,
        precip_probability
    FROM `warehouse-490402`.`dbt_dev_staging`.`stg_rideshare`
    WHERE short_summary IS NOT NULL
),

final AS (
    SELECT
        short_summary,
        long_summary,
        icon,
        temperature_c,
        precip_intensity,
        precip_probability,

        -- Phân khúc nhiệt độ (°C)
        CASE
            WHEN temperature_c < 0  THEN 'Freezing'
            WHEN temperature_c < 15 THEN 'Cold'
            WHEN temperature_c < 30 THEN 'Mild'
            ELSE 'Hot'
        END AS temperature_band,

        -- Phân mức mưa (mm/h)
        CASE
            WHEN precip_intensity = 0              THEN 'None'
            WHEN precip_intensity <= 2.5           THEN 'Light'
            WHEN precip_intensity <= 7.6           THEN 'Moderate'
            ELSE 'Heavy'
        END AS rain_intensity_level

    FROM distinct_weather
)

SELECT
    -- 1) Surrogate key: summary | temperature_band | rain_intensity_level
    TO_HEX(MD5(CONCAT(
        COALESCE(short_summary, ''),
        '|',
        COALESCE(temperature_band, ''),
        '|',
        COALESCE(rain_intensity_level, '')
    )))                                    AS weather_key,

    -- 2) Tóm tắt ngắn
    short_summary                         AS summary_short,

    -- 3) Phân khúc nhiệt độ
    temperature_band                        AS temperature_band,

    -- 4) Mức mưa
    rain_intensity_level                    AS rain_intensity_level,

    -- 5) Độ nghiêm trọng gió: không có wind_gust trong staging → set Unknown
    'Unknown'                               AS wind_severity,

    -- 6) Cờ tuyết, ưu tiên text trước, sau đó sleet/flurries, cuối cùng vật lý (mưa + ≤0°C)
    CASE
        WHEN LOWER(icon)            LIKE '%snow%'
          OR LOWER(short_summary) LIKE '%snow%'
          OR LOWER(long_summary)    LIKE '%snow%'
            THEN 1
        WHEN LOWER(icon)            LIKE '%sleet%'
          OR LOWER(short_summary) LIKE '%flurries%'
            THEN 1
        WHEN precip_intensity > 0 AND temperature_c <= 0
            THEN 1
        ELSE 0
    END                                     AS is_snowing,

    -- 7) Mức độ thời tiết tổng thể
    CASE
        WHEN short_summary IN ('Rain', 'Heavy Rain') THEN 'Extreme'
        WHEN temperature_c < 0                        THEN 'Extreme'
        WHEN LOWER(short_summary) IN ('drizzle', 'foggy', 'light rain')
          OR precip_intensity > 0                     THEN 'Harsh'
        ELSE                                               'Normal'
    END                                     AS weather_severity

FROM final
ORDER BY summary_short
    );
  