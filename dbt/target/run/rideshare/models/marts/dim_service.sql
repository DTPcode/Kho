
  
    

    create or replace table `warehouse-490402`.`dbt_dev_marts`.`dim_service`
      
    
    

    
    OPTIONS()
    as (
      -- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FILE: models/marts/dim_service.sql                            ║
-- ║  LÀM GÌ: Tạo Dimension bảng dịch vụ xe                        ║
-- ║  INPUT : stg_rideshare                                         ║
-- ║  OUTPUT: marts.dim_service                                     ║
-- ╚══════════════════════════════════════════════════════════════════╝
--
-- Bảng này map service_name → segment + vehicle_size
-- Theo đúng bảng lookup trong tài liệu thiết kế của bạn:
--
--   Lyft        → standard,   Regular
--   UberX       → standard,   Regular
--   Shared      → Shared,     Regular
--   UberPool    → Shared,     Regular
--   Lyft XL     → standard,   Large
--   UberXL      → standard,   Large
--   Lux         → premium,    Regular
--   Black       → premium,    Regular
--   Lux Black   → premium,    Regular
--   Lux Black XL→ Premium,    Large
--   Black SUV   → Premium,    Large
--   WAV         → Accessible, Special

WITH distinct_services AS (
    SELECT DISTINCT
        service_name,
        cab_type
    FROM `warehouse-490402`.`dbt_dev_staging`.`stg_rideshare`
    WHERE service_name IS NOT NULL
)

SELECT
    -- Surrogate Key: MD5 từ service_name
    TO_HEX(MD5(service_name))   AS service_id,

    service_name,
    cab_type,

    -- Phân khúc dịch vụ theo tài liệu thiết kế
    CASE service_name
        WHEN 'Shared'       THEN 'Shared'
        WHEN 'UberPool'     THEN 'Shared'
        WHEN 'Lux'          THEN 'Premium'
        WHEN 'Black'        THEN 'Premium'
        WHEN 'Lux Black'    THEN 'Premium'
        WHEN 'Lux Black XL' THEN 'Premium'
        WHEN 'Black SUV'    THEN 'Premium'
        WHEN 'WAV'          THEN 'Accessible'
        ELSE 'Standard'     -- Lyft, UberX, Lyft XL, UberXL
    END                         AS segment,

    -- Kích thước xe
    CASE service_name
        WHEN 'Lyft XL'      THEN 'Large'
        WHEN 'UberXL'       THEN 'Large'
        WHEN 'Lux Black XL' THEN 'Large'
        WHEN 'Black SUV'    THEN 'Large'
        WHEN 'WAV'          THEN 'Special'
        ELSE 'Regular'
    END                         AS vehicle_size

FROM distinct_services
ORDER BY cab_type, service_name
    );
  