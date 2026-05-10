
  
    

    create or replace table `warehouse-490402`.`dbt_dev_marts`.`fct_performance`
      
    
    

    
    OPTIONS()
    as (
      -- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FILE: models/marts/fct_performance.sql                        ║
-- ║  LÀM GÌ: Fact hiệu suất hoạt động (đã aggregate)              ║
-- ║  INPUT : fct_trip + dim tables                                  ║
-- ║  OUTPUT: marts.fct_performance                                 ║
-- ╚══════════════════════════════════════════════════════════════════╝
--
-- Khác fct_trip như thế nào?
-- ───────────────────────────
-- fct_trip       = 1 row / 1 chuyến xe (chi tiết nhất)
-- fct_performance = 1 row / 1 ngày + 1 giờ + 1 khu vực + 1 dịch vụ + 1 thời tiết
--                  (đã gộp lại, dùng cho báo cáo tổng hợp)
--
-- Ví dụ:
--   fct_trip có 50 chuyến từ "north station" ngày 16/12
--   fct_performance có 1 dòng: north station, 16/12, trip_count=50, total_revenue=...

SELECT
    -- ── Foreign Keys ──────────────────────────────────────────────
    date_id,
    time_id,
    source_location_id                          AS location_id,
    service_id,
    weather_id,

    -- ── Measures (đã aggregate) ───────────────────────────────────
    -- Số chuyến xe trong tổ hợp này
    COUNT(trip_id)                              AS trip_count,

    -- Hệ số surge trung bình
    ROUND(AVG(surge_multiplier), 2)             AS avg_surge,

    -- Tổng doanh thu
    ROUND(SUM(price), 2)                        AS total_revenue,

    -- Thêm avg_price và avg_distance để phân tích thêm
    ROUND(AVG(price), 2)                        AS avg_price,
    ROUND(AVG(distance), 2)                     AS avg_distance

FROM `warehouse-490402`.`dbt_dev_marts`.`fct_trip`

-- GROUP BY tất cả FK — tức là mỗi tổ hợp unique = 1 dòng
GROUP BY
    date_id,
    time_id,
    source_location_id,
    service_id,
    weather_id
    );
  