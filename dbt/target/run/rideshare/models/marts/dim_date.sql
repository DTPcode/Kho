
  
    

    create or replace table `warehouse-490402`.`dbt_dev_marts`.`dim_date`
      
    
    

    
    OPTIONS()
    as (
      -- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FILE: models/marts/dim_date.sql                               ║
-- ║  LÀM GÌ: Tạo Dimension bảng ngày                              ║
-- ║  INPUT : stg_rideshare                                         ║
-- ║  OUTPUT: marts.dim_date                                        ║
-- ╚══════════════════════════════════════════════════════════════════╝
--
-- dim_date là gì?
-- ───────────────
-- Thay vì lưu "2018-12-16" trong fct_trip rồi mỗi lần query
-- phải tính toán "ngày đó là thứ mấy? quý mấy?"
-- → dim_date tính sẵn hết, fct_trip chỉ cần lưu date_id để JOIN.
--
-- Ví dụ: date_id = "20181216"
-- JOIN với dim_date → biết ngay: Chủ nhật, Quý 4, Tuần 50, 2018
--
-- DISTINCT là gì?
-- ────────────────
-- CSV có 1,500 dòng nhưng chỉ có vài chục ngày khác nhau.
-- DISTINCT lấy mỗi ngày 1 lần, không bị trùng.

WITH all_dates AS (
    -- Lấy tất cả các ngày có trong data, không trùng
    SELECT DISTINCT trip_date AS fulldate
    FROM `warehouse-490402`.`dbt_dev_staging`.`stg_rideshare`
    WHERE trip_date IS NOT NULL
)

SELECT
    -- Surrogate Key: định dạng YYYYMMDD
    -- Ví dụ: DATE '2018-12-16' → "20181216"
    FORMAT_DATE('%Y%m%d', fulldate)             AS date_id,

    fulldate,

    -- Ngày trong tháng (1-31)
    EXTRACT(DAY   FROM fulldate)                AS day_of_month,

    -- Ngày trong tuần (1=Thứ 2, 7=Chủ nhật theo chuẩn ISO)
    EXTRACT(DAYOFWEEK FROM fulldate)            AS day_of_week,


    -- Ngày thứ bao nhiêu trong năm (1-366)
    EXTRACT(DAYOFYEAR FROM fulldate)            AS day_of_year,

    -- Tuần thứ bao nhiêu trong năm (1-53)
    EXTRACT(WEEK FROM fulldate)                 AS week_of_year,

    -- Tháng (1-12)
    EXTRACT(MONTH FROM fulldate)                AS month_of_year,

    -- Tên tháng tiếng Anh: January, February...
    FORMAT_DATE('%B', fulldate)                 AS month_name,

    -- Quý (1-4)
    EXTRACT(QUARTER FROM fulldate)              AS quarter,

    -- Năm
    EXTRACT(YEAR FROM fulldate)                 AS year,

    -- Cuối tuần không? (Thứ 7=7, Chủ nhật=1 theo BigQuery)
    CASE
        WHEN EXTRACT(DAYOFWEEK FROM fulldate) IN (1, 7) THEN 1
        ELSE 0
    END                                         AS is_weekend,

    -- is_holiday: data Kaggle không có ngày lễ thật
    -- → mặc định 0, có thể update sau nếu cần
    0                                           AS is_holiday

FROM all_dates
ORDER BY fulldate
    );
  