
  
    

    create or replace table `warehouse-490402`.`dbt_dev_marts`.`fct_trip`
      
    
    

    
    OPTIONS()
    as (
      -- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FILE: models/marts/fct_trip.sql                               ║
-- ║  LÀM GÌ: Fact table giao dịch chuyến đi                       ║
-- ║  INPUT : stg_rideshare + tất cả dim tables                     ║
-- ║  OUTPUT: marts.fct_trip                                        ║
-- ╚══════════════════════════════════════════════════════════════════╝
--
-- Fact table là gì?
-- ──────────────────
-- Bảng trung tâm của Star Schema.
-- Mỗi dòng = 1 chuyến xe.
-- Không lưu thông tin mô tả (tên, địa chỉ...) — chỉ lưu FK và measures.
-- Muốn biết tên khu vực → JOIN với dim_location.
-- Muốn biết tên dịch vụ → JOIN với dim_service.
--
-- Tại sao lưu FK thay vì tên trực tiếp?
-- ──────────────────────────────────────
-- Nếu tên khu vực thay đổi → chỉ sửa 1 chỗ trong dim_location,
-- fct_trip không cần đụng vào.
-- Ngoài ra FK (INT/STRING ngắn) tiết kiệm storage hơn lưu chuỗi dài.

WITH stg AS (
    SELECT * FROM `warehouse-490402`.`dbt_dev_staging`.`stg_rideshare`
),

dim_date AS (
    SELECT date_id, fulldate FROM `warehouse-490402`.`dbt_dev_marts`.`dim_date`
),

dim_time AS (
    SELECT time_id, full_time FROM `warehouse-490402`.`dbt_dev_marts`.`dim_time`
),

dim_location AS (
    SELECT location_id, location_name FROM `warehouse-490402`.`dbt_dev_marts`.`dim_location`
),

dim_service AS (
    SELECT service_id, service_name FROM `warehouse-490402`.`dbt_dev_marts`.`dim_service`
),

dim_weather AS (
    SELECT weather_key, short_summary, temperature_band,
           precipitation_band, weather_severity
    FROM `warehouse-490402`.`dbt_dev_marts`.`dim_weather`
)

SELECT
    -- ── Primary Key ───────────────────────────────────────────────
    stg.trip_id,

    -- ── Foreign Keys ──────────────────────────────────────────────
    -- Lấy date_id từ dim_date bằng cách match ngày
    d.date_id,

    -- Lấy time_id từ dim_time bằng cách match giờ
    t.time_id,

    -- Role-playing dimension: cùng dim_location, 2 vai trò khác nhau
    src.location_id     AS source_location_id,
    dst.location_id     AS dest_location_id,

    -- FK sang dim_service
    svc.service_id,

    -- FK sang dim_weather: match theo short_summary + phân loại nhiệt độ
    -- COALESCE phòng trường hợp không tìm thấy trong dim
    w.weather_key AS weather_id,

     -- Lưu thêm tên khu vực và thời tiết để tiện phân tích mà không cần JOIN

    -- ── Measures (số liệu đo lường) ───────────────────────────────
    stg.price,
    stg.original_price,
    stg.surge_uplift_amount,
    stg.distance,
    stg.surge_multiplier

FROM stg

-- JOIN dim_date: match theo ngày
LEFT JOIN dim_date d
    ON d.fulldate = stg.trip_date

-- JOIN dim_time: match theo giờ
LEFT JOIN dim_time t
    ON t.full_time = stg.trip_time

-- JOIN dim_location cho điểm ĐÓN (source)
LEFT JOIN dim_location src
    ON src.location_name = stg.source_location

-- JOIN dim_location cho điểm ĐẾN (destination) — cùng bảng, alias khác
LEFT JOIN dim_location dst
    ON dst.location_name = stg.dest_location

-- JOIN dim_service
LEFT JOIN dim_service svc
    ON svc.service_name = stg.service_name

-- JOIN dim_weather: match theo short_summary + temperature_band
LEFT JOIN dim_weather w
    ON w.summary_short = stg.short_summary
    AND w.temperature_band = CASE
        WHEN stg.temperature_c < 0  THEN 'Freezing'
        WHEN stg.temperature_c < 15 THEN 'Cold'
        ELSE 'Mild'
    END

-- Chỉ lấy dòng có price (đã lọc ở stg nhưng lọc thêm cho chắc)
WHERE stg.price IS NOT NULL
    );
  