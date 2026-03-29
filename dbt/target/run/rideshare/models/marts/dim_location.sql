
  
    

    create or replace table `warehouse-490402`.`dbt_dev_marts`.`dim_location`
      
    
    

    
    OPTIONS()
    as (
      -- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FILE: models/marts/dim_location.sql                           ║
-- ║  LÀM GÌ: Tạo Dimension bảng vị trí                            ║
-- ║  INPUT : stg_rideshare                                         ║
-- ║  OUTPUT: marts.dim_location                                    ║
-- ╚══════════════════════════════════════════════════════════════════╝
--
-- Role-playing Dimension là gì?
-- ──────────────────────────────
-- fct_trip có 2 FK đến dim_location:
--   source_location_id → điểm ĐÓN
--   dest_location_id   → điểm ĐẾN
-- Cùng dùng 1 bảng dim_location nhưng với 2 vai trò khác nhau.
-- Đây gọi là "Role-playing Dimension" — đặc điểm của Star Schema.
--
-- Bảng này chỉ có 12 khu vực ở Boston
-- → MD5() tạo surrogate key từ tên khu vực

WITH source_locations AS (
    SELECT DISTINCT source_location AS location_name
    FROM `warehouse-490402`.`dbt_dev_staging`.`stg_rideshare`
    WHERE source_location IS NOT NULL
),

dest_locations AS (
    SELECT DISTINCT dest_location AS location_name
    FROM `warehouse-490402`.`dbt_dev_staging`.`stg_rideshare`
    WHERE dest_location IS NOT NULL
),

-- Gộp source và destination lại, lấy unique
all_locations AS (
    SELECT location_name FROM source_locations
    UNION DISTINCT
    SELECT location_name FROM dest_locations
)

SELECT
    -- Surrogate Key: MD5 hash từ tên khu vực
    -- MD5() tạo ra 1 chuỗi unique cho mỗi tên khác nhau
    -- Ví dụ: "north station" → "a1b2c3d4e5f6..."
    TO_HEX(MD5(location_name))                  AS location_id,

    -- Tên khu vực đã lowercase từ stg_rideshare
    location_name

FROM all_locations
ORDER BY location_name
    );
  