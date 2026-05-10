
  
    

    create or replace table `warehouse-490402`.`dbt_dev_marts`.`dim_weather`
      
    
    

    
    OPTIONS()
    as (
      -- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FILE: models/marts/dim_weather.sql                            ║
-- ║  LÀM GÌ: Dimension thời tiết (phân loại + deduplicate)        ║
-- ║  INPUT : stg_rideshare                                         ║
-- ║  OUTPUT: marts.dim_weather                                     ║
-- ╚══════════════════════════════════════════════════════════════════╝
--
-- Mỗi row = 1 tổ hợp duy nhất (short_summary + temperature_band + rain_intensity_level)
-- GROUP BY trên 3 cột derived (không phải raw) → đảm bảo weather_key unique
-- → tránh phồng dữ liệu khi fct_trip JOIN vào

WITH classified AS (
    -- Bước 1: Phân loại từng dòng staging thành các band
    SELECT
        short_summary,
        temperature_c,
        precip_intensity,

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

    FROM `warehouse-490402`.`dbt_dev_staging`.`stg_rideshare`
    WHERE short_summary IS NOT NULL
),

grouped AS (
    -- Bước 2: GROUP BY 3 cột tạo nên weather_key
    -- → mỗi tổ hợp chỉ xuất hiện 1 lần (unique)
    -- Dùng MAX(severity_score) cho weather_severity: lấy mức nghiêm trọng nhất
    SELECT
        short_summary,
        temperature_band,
        rain_intensity_level,

        -- severity_score: worst-case severity trong nhóm
        -- 3 = Extreme, 2 = Harsh, 1 = Normal
        MAX(CASE
            WHEN short_summary IN ('Rain', 'Heavy Rain') THEN 3
            WHEN temperature_c < 0                        THEN 3
            WHEN LOWER(short_summary) IN ('drizzle', 'foggy', 'light rain')
              OR precip_intensity > 0                     THEN 2
            ELSE 1
        END) AS severity_score

    FROM classified
    GROUP BY short_summary, temperature_band, rain_intensity_level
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
    short_summary,

    -- 3) Phân khúc nhiệt độ
    temperature_band,

    -- 4) Mức mưa
    rain_intensity_level,

    -- 5) Mức độ thời tiết tổng thể (convert score → label)
    CASE severity_score
        WHEN 3 THEN 'Extreme'
        WHEN 2 THEN 'Harsh'
        ELSE        'Normal'
    END                                     AS weather_severity

FROM grouped
ORDER BY short_summary, temperature_band
    );
  