
  
    

    create or replace table `warehouse-490402`.`dbt_dev_marts`.`dim_time`
      
    
    

    
    OPTIONS()
    as (
      -- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FILE: models/marts/dim_time.sql                               ║
-- ║  LÀM GÌ: Tạo Dimension bảng giờ (96 block 15 phút cố định)    ║
-- ║  INPUT : Không phụ thuộc data (self-generated)                  ║
-- ║  OUTPUT: marts.dim_time                                        ║
-- ╚══════════════════════════════════════════════════════════════════╝
--
-- TẠI SAO TỐI ƯU?
-- ────────────────
-- Phiên bản cũ: SELECT DISTINCT trip_time → 11K+ dòng (mỗi giây khác = 1 dòng)
--   → Khi data tăng → dim_time phình to → vi phạm nguyên tắc dimension nhỏ gọn
--
-- Phiên bản mới: Generate cố định 96 block (24h × 4 block/h)
--   → Luôn đúng 96 dòng bất kể data lớn bao nhiêu
--   → Độ lấp đầy (fill rate) tối ưu: mỗi dòng đại diện 1 khung giờ có ý nghĩa
--   → dim_date đã xử lý ngày → dim_time chỉ cần xử lý khung giờ trong ngày
--
-- CÁCH HOẠT ĐỘNG:
-- ────────────────
-- 1. UNNEST(GENERATE_ARRAY(0, 95)) tạo 96 số: 0, 1, 2, ..., 95
-- 2. Mỗi số → tính ra hour và minute_start:
--    slot 0  → 00:00    slot 1  → 00:15    slot 2  → 00:30    slot 3  → 00:45
--    slot 4  → 01:00    slot 5  → 01:15    ...
--    slot 95 → 23:45
-- 3. time_id = "0000", "0015", "0030", ..., "2345"

WITH time_slots AS (
    -- Tạo 96 slot (0-95), mỗi slot = 1 block 15 phút
    SELECT slot
    FROM UNNEST(GENERATE_ARRAY(0, 95)) AS slot
),

time_calc AS (
    -- Tính hour và minute từ slot number
    -- slot 0 → hour=0, min=0   |  slot 5 → hour=1, min=15
    SELECT
        slot,
        DIV(slot, 4)          AS hour,        -- 0-23
        MOD(slot, 4) * 15     AS minute_start  -- 0, 15, 30, 45
    FROM time_slots
)

SELECT
    -- ── Surrogate Key ───────────────────────────────────────────
    -- Format HHMM: "0000", "0015", "0030", ..., "2345"
    CONCAT(
        LPAD(CAST(hour AS STRING), 2, '0'),
        LPAD(CAST(minute_start AS STRING), 2, '0')
    )                                           AS time_id,

    -- ── Giờ trong ngày (0-23) ──────────────────────────────────
    hour,

    -- ── Sáng/Chiều ─────────────────────────────────────────────
    CASE
        WHEN hour < 12 THEN 'AM'
        ELSE 'PM'
    END                                         AS am_pm,

    -- ── Block 15 phút ──────────────────────────────────────────
    -- Ví dụ: "09:30 - 09:44"
    CONCAT(
        LPAD(CAST(hour AS STRING), 2, '0'), ':',
        LPAD(CAST(minute_start AS STRING), 2, '0'),
        ' - ',
        LPAD(CAST(hour AS STRING), 2, '0'), ':',
        LPAD(CAST(minute_start + 14 AS STRING), 2, '0')
    )                                           AS time_block_15,

    -- ── Block 60 phút ──────────────────────────────────────────
    -- Ví dụ: "09:00 - 09:59"
    CONCAT(
        LPAD(CAST(hour AS STRING), 2, '0'), ':00 - ',
        LPAD(CAST(hour AS STRING), 2, '0'), ':59'
    )                                           AS time_block_60,

    -- ── Khung giờ trong ngày ────────────────────────────────────
    CASE
        WHEN hour BETWEEN  5 AND 11 THEN 'Morning'
        WHEN hour BETWEEN 12 AND 17 THEN 'Afternoon'
        WHEN hour BETWEEN 18 AND 21 THEN 'Evening'
        ELSE 'Night'
    END                                         AS time_of_day_period,

    -- ── Giờ cao điểm? ──────────────────────────────────────────
    -- Sáng: 7-9h, Chiều: 17-19h
    CASE
        WHEN hour BETWEEN  7 AND  9 THEN 1
        WHEN hour BETWEEN 17 AND 19 THEN 1
        ELSE 0
    END                                         AS is_rush_hour

FROM time_calc
ORDER BY hour, minute_start
    );
  