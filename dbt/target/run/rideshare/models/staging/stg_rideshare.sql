

  create or replace view `warehouse-490402`.`dbt_dev_staging`.`stg_rideshare`
  OPTIONS()
  as -- ╔══════════════════════════════════════════════════════════════════╗
-- ║  FILE: models/staging/stg_rideshare.sql                        ║
-- ║  LÀM GÌ: Clean data từ raw → chuẩn bị cho Fact/Dim (Ngày 3)  ║
-- ║  INPUT : rawdata_1.rideshare_data  (do Ngày 1 tạo)            ║
-- ║  OUTPUT: staging.stg_rideshare     (dbt tự tạo)               ║
-- ╚══════════════════════════════════════════════════════════════════╝
--
-- Staging model làm gì?
-- ─────────────────────
-- Nhìn vào data raw, có 3 vấn đề cần fix:
--
--   1. short_summary có khoảng trắng thừa: " Mostly Cloudy "
--      → cần TRIM() để thành "Mostly Cloudy"
--
--   2. timestamp là số nguyên: 1544952608
--      → cần convert sang ngày: 2018-12-16
--      → cần convert sang giờ: 09:30:00
--
--   3. Tên cột không nhất quán: "precipIntensity" (viết hoa giữa)
--      → đổi thành "precip_intensity" (snake_case — chuẩn trong DWH)
--
-- Nguyên tắc staging:
-- ───────────────────
-- CHỈ clean và đổi tên. KHÔNG tính toán business logic.
-- Ví dụ: KHÔNG tính "price_per_mile = price / distance" ở đây.
-- Việc đó là của Ngày 3 (marts layer).


WITH raw_data AS (
    -- Bước 1: Lấy data thô từ raw layer
    -- Đây là CTE (Common Table Expression) — giống như bảng tạm
    -- CTE giúp chia SQL thành từng bước nhỏ, dễ đọc hơn
    SELECT *
    FROM `warehouse-490402`.`rawdata_1`.`rideshare_data`
),

cleaned AS (
    -- Bước 2: Clean và đổi tên cột
    SELECT
        -- ── Định danh ──────────────────────────────────────────────
        id                                  AS trip_id,
        -- Đổi tên "id" → "trip_id" để rõ nghĩa hơn

        -- ── Thời gian ───────────────────────────────────────────────
        -- timestamp là Unix timestamp (số giây từ 1970-01-01)
        -- TIMESTAMP_SECONDS() convert số giây → TIMESTAMP
        -- Ví dụ: 1544952608 → 2018-12-16 09:30:08 UTC
        TIMESTAMP_SECONDS(timestamp)        AS trip_timestamp,

        -- DATE() lấy phần ngày từ TIMESTAMP
        -- Ví dụ: 2018-12-16 09:30:08 → 2018-12-16
        DATE(TIMESTAMP_SECONDS(timestamp))  AS trip_date,

        -- TIME() lấy phần giờ từ TIMESTAMP
        -- Ví dụ: 2018-12-16 09:30:08 → 09:30:08
        TIME(TIMESTAMP_SECONDS(timestamp))  AS trip_time,

        CAST(hour  AS INT64)                AS hour,
        CAST(day   AS INT64)                AS day,
        CAST(month AS INT64)                AS month,
        CAST(is_weekend AS INT64)           AS is_weekend,

        -- ── Địa điểm ────────────────────────────────────────────────
        -- LOWER() → chuyển thành chữ thường
        -- TRIM()  → xóa khoảng trắng đầu/cuối
        -- Ví dụ: "  Haymarket Square  " → "haymarket square"
        LOWER(TRIM(raw_data.source))                 AS source_location,
        LOWER(TRIM(raw_data.destination))            AS dest_location,

        -- ── Dịch vụ ─────────────────────────────────────────────────
        TRIM(raw_data.cab_type)                      AS cab_type,
        TRIM(raw_data.name)                          AS service_name,
        TRIM(raw_data.product_id)                    AS product_id,

        -- ── Thời tiết ────────────────────────────────────────────────
        -- short_summary trong raw có khoảng trắng: " Mostly Cloudy "
        -- TRIM() xóa khoảng trắng đầu/cuối → "Mostly Cloudy"
        TRIM(raw_data.short_summary)                 AS short_summary,
        TRIM(raw_data.long_summary)                  AS long_summary,
        LOWER(TRIM(raw_data.icon))                   AS icon,
        CAST(raw_data.temperature      AS FLOAT64)   AS temperature_f,

        -- Convert Fahrenheit → Celsius
        -- Công thức: (F - 32) × 5/9
        ROUND(
            (CAST(raw_data.temperature AS FLOAT64) - 32) * 5 / 9,
            1
        )                                   AS temperature_c,

        CAST(raw_data.precipIntensity   AS FLOAT64)  AS precip_intensity,
        CAST(raw_data.precipProbability AS FLOAT64)  AS precip_probability,

        -- ── Measures ─────────────────────────────────────────────────
        CAST(raw_data.price            AS FLOAT64)   AS price,
        CAST(raw_data.distance         AS FLOAT64)   AS distance,
        CAST(raw_data.surge_multiplier AS FLOAT64)   AS surge_multiplier,
                -- Giá gốc (chưa áp surge). Nếu surge_multiplier trống/0 thì giữ nguyên giá hiện tại
                CAST(raw_data.price AS FLOAT64)
                    / COALESCE(NULLIF(CAST(raw_data.surge_multiplier AS FLOAT64), 0), 1) AS original_price,
                -- Phần tiền tăng thêm do surge
                CAST(raw_data.price AS FLOAT64)
                    - (CAST(raw_data.price AS FLOAT64)
                             / COALESCE(NULLIF(CAST(raw_data.surge_multiplier AS FLOAT64), 0), 1)) AS surge_uplift_amount,

        -- ── Audit ────────────────────────────────────────────────────
        -- Giữ lại _extracted_at để biết data được load lúc nào
        _extracted_at

    FROM raw_data

    -- Lọc bỏ các dòng không có giá trị quan trọng
    WHERE id        IS NOT NULL
      AND timestamp IS NOT NULL
      AND price     IS NOT NULL
)

-- Bước 3: SELECT cuối cùng — dbt dùng cái này để tạo bảng/view
SELECT * FROM cleaned;

