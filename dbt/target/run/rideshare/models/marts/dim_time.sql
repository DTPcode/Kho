
  
    

    create or replace table `warehouse-490402`.`dbt_dev_marts`.`dim_time`
      
    
    

    
    OPTIONS()
    as (
      -- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FILE: models/marts/dim_time.sql                               ║
-- ║  LÀM GÌ: Tạo Dimension bảng giờ (chi tiết đến 15 phút)        ║
-- ║  INPUT : stg_rideshare                                         ║
-- ║  OUTPUT: marts.dim_time                                        ║
-- ╚══════════════════════════════════════════════════════════════════╝
--
-- dim_time lưu thông tin giờ đã được phân tích sẵn:
-- time_id = "0930" → 9 giờ 30 phút
-- → biết ngay: Buổi sáng (Morning), AM, giờ cao điểm (rush hour)

WITH all_times AS (
    -- Lấy tất cả các giờ có trong data, không trùng
    SELECT DISTINCT trip_time AS full_time
    FROM `warehouse-490402`.`dbt_dev_staging`.`stg_rideshare`
    WHERE trip_time IS NOT NULL
)

SELECT
    -- Surrogate Key: định dạng HHMM
    -- Ví dụ: TIME '09:30:00' → "0930"
    FORMAT_TIME('%H%M', full_time)              AS time_id,

    full_time,

    -- Giờ trong ngày (0-23)
    EXTRACT(HOUR   FROM full_time)              AS hour,



    -- Sáng/Chiều
    CASE
        WHEN EXTRACT(HOUR FROM full_time) < 12 THEN 'AM'
        ELSE 'PM'
    END                                         AS am_pm,
    CONCAT(
        FORMAT_TIME('%H:', full_time),
        LPAD(CAST(FLOOR(EXTRACT(MINUTE FROM full_time) / 15) * 15 AS STRING), 2, '0'),
        ' - ',
        FORMAT_TIME('%H:', full_time),
        LPAD(CAST(FLOOR(EXTRACT(MINUTE FROM full_time) / 15) * 15 + 14 AS STRING), 2, '0')
    )                                           AS time_block_15,
    -- Khung thời gian 60 phút: 00:00-00:59, 01:00-01:59, ...
    CONCAT(
        FORMAT_TIME('%H:00', full_time), ' - ',
        FORMAT_TIME('%H:59', full_time)
    )                                           AS time_block_60,
    -- Khung giờ trong ngày
    CASE
        WHEN EXTRACT(HOUR FROM full_time) BETWEEN  5 AND 11 THEN 'Morning'
        WHEN EXTRACT(HOUR FROM full_time) BETWEEN 12 AND 17 THEN 'Afternoon'
        WHEN EXTRACT(HOUR FROM full_time) BETWEEN 18 AND 21 THEN 'Evening'
        ELSE 'Night'
    END                                         AS time_of_day_period,

    -- Giờ cao điểm?
    -- Sáng: 7-9h, Chiều: 17-19h
    CASE
        WHEN EXTRACT(HOUR FROM full_time) BETWEEN  7 AND  9 THEN 1
        WHEN EXTRACT(HOUR FROM full_time) BETWEEN 17 AND 19 THEN 1
        ELSE 0
    END                                         AS is_rush_hour
    
FROM all_times
ORDER BY full_time
    );
  