import csv                    # Thư viện đọc file CSV có sẵn trong Python
import logging                # Thư viện ghi log (để biết chương trình đang làm gì)
from datetime import datetime # Làm việc với ngày giờ
from pathlib import Path      # Làm việc với đường dẫn file

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s  %(levelname)s  %(message)s"
    # Kết quả sẽ trông như:  2024-01-15 09:30:01  INFO  Đang đọc file...
)
logger = logging.getLogger(__name__)

class rideshare_data_extractor:
    COLUMNS_TO_KEEP = [
        # ── Định danh chuyến đi ──
        "id",               # Mã chuyến đi duy nhất (UUID)
        "timestamp",        # Unix timestamp (số giây từ 1970) → dùng để tạo date_id, time_id
 
        # ── Thời gian (để tạo Dim_Date và Dim_Time sau) ──
        "hour",             # Giờ trong ngày (0-23)
        "day",              # Ngày trong tháng (1-31)
        "month",            # Tháng (1-12)
        "datetime",         # Chuỗi ngày giờ dạng "16/12/2018 9:30"
 
        # ── Địa điểm (để tạo Dim_Location sau) ──
        "source",           # Điểm đón, ví dụ: "haymarket square"
        "destination",      # Điểm đến, ví dụ: "north station"
 
        # ── Dịch vụ (để tạo Dim_Service sau) ──
        "cab_type",         # Hãng xe: "Lyft" hoặc "Uber"
        "name",             # Loại dịch vụ: "Shared", "Lux", "UberX"...
        "product_id",       # Mã sản phẩm: "lyft_line", "lyft_premier"...
 
        # ── Thời tiết (để tạo Dim_Weather sau) ──
        "long_summary",     # Mô tả thời tiết đầy đủ
        "icon",             # Icon thời tiết (API trả về dạng snake/lower)
        "temperature",      # Nhiệt độ (Fahrenheit)
        "short_summary",    # Tóm tắt thời tiết: "Clear", "Rain", "Cloudy"...
        "precipIntensity",  # Cường độ mưa/tuyết (0.0 = không mưa)
        "precipProbability",# Xác suất mưa (0.0 đến 1.0)
 
        # ── Measures = số liệu đo lường (sẽ vào Fact table) ──
        "price",            # Giá chuyến đi (USD)
        "distance",         # Quãng đường (miles)
        "surge_multiplier", # Hệ số tăng giá (1.0 = không tăng, 3.0 = tăng 3x)
 
        # ── Cột bổ sung ──
        "is_weekend",       # Cuối tuần không? 1 = có, 0 = không
    ]
    def __init__(self, file_path: str, batch_size: int = 10_000):
        self.file_path = Path(file_path)
        self.batch_size = batch_size
        if not self.file_path.exists():
                raise FileNotFoundError(
                    f"Không tìm thấy file: {self.file_path}\n"
                    f"Kiểm tra lại đường dẫn!"
                )
    
        logger.info(f"Extractor sẵn sàng đọc: {self.file_path}")
    def get_total_rows(self) -> int:
        """Đếm tổng số dòng trong file CSV (không tính header)."""
        with open(self.file_path, newline='', encoding='utf-8') as f:
            return sum(1 for _ in f) - 1 
        
    def extract(self):
        total_rows  = self.get_total_rows()
        rows_read   = 0
        batch       = []    # List tạm chứa các dòng đang đọc
        logger.info(f"Bắt đầu đọc {total_rows:,} dòng từ {self.file_path.name}")
        with open(self.file_path, encoding="utf-8") as f:
            reader = csv.DictReader(f)
            # DictReader đọc mỗi dòng thành dict
            # Ví dụ: {"id": "abc123", "price": "5.0", "source": "north station", ...}
 
            for raw_row in reader:
                # Xử lý từng dòng
                cleaned_row = self._process_row(raw_row)
 
                # Bỏ qua dòng lỗi (price trống, id trống)
                if cleaned_row is None:
                    continue
 
                batch.append(cleaned_row)
 
                # Khi đủ batch_size → yield (trả về) batch này
                if len(batch) >= self.batch_size:
                    rows_read += len(batch)
                    pct = rows_read / total_rows * 100
                    logger.info(f"  Tiến độ: {rows_read:,}/{total_rows:,} ({pct:.1f}%)")
                    yield batch
                    batch = []  # Reset batch, đọc tiếp
 
        # Trả về phần còn lại (batch cuối thường < batch_size)
        if batch:
            rows_read += len(batch)
            logger.info(f"  Tiến độ: {rows_read:,}/{total_rows:,} (100%)")
            yield batch
 
        logger.info(f"Đọc xong! Tổng cộng: {rows_read:,} dòng hợp lệ")
        
        
    def _process_row(self, raw_row: dict) -> dict | None:
        """
        Xử lý 1 dòng CSV thô → trả về dict đã xử lý.
 
        Tại sao có hàm này?
        ───────────────────
        CSV lưu TẤT CẢ dưới dạng string (chữ).
        Khi đọc lên Python, mọi thứ đều là string:
            "5.0"  → phải chuyển thành float 5.0
            "1"    → phải chuyển thành int 1
            " Mostly Cloudy " → phải strip() bỏ khoảng trắng
 
        Trả về None nếu dòng bị lỗi → vòng lặp sẽ bỏ qua dòng đó.
 
        Lưu ý quan trọng:
        ─────────────────
        Ở đây chỉ làm những việc BẮT BUỘC để đưa data vào BigQuery.
        KHÔNG làm: tạo surrogate key, categorize nhiệt độ, join bảng.
        Những việc đó là của dbt (Ngày 2, 3).
        """
 
        # ── Kiểm tra các cột bắt buộc phải có ──
        # Nếu không có id hoặc timestamp → dòng này vô nghĩa → bỏ qua
        if not raw_row.get("id", "").strip():
            return None
        if not raw_row.get("timestamp", "").strip():
            return None
 
        # ── Chỉ lấy những cột cần thiết ──
        # (Bỏ đi 38 cột không dùng như windGustTime, sunriseTime...)
        row = {col: raw_row.get(col, "").strip()
               for col in self.COLUMNS_TO_KEEP}
 
        # ── Convert kiểu dữ liệu ──
        # Dùng _safe_float() và _safe_int() thay vì float() trực tiếp
        # vì nếu có ô trống → float("") sẽ báo lỗi, làm chết cả pipeline
 
        # Số thực (float)
        row["price"]            = _safe_float(row["price"])
        row["distance"]         = _safe_float(row["distance"])
        row["surge_multiplier"] = _safe_float(row["surge_multiplier"])
        row["temperature"]      = _safe_float(row["temperature"])
        row["precipIntensity"]  = _safe_float(row["precipIntensity"])
        row["precipProbability"]= _safe_float(row["precipProbability"])
 
        # Số nguyên (int)
        row["timestamp"]        = _safe_int(row["timestamp"])
        row["hour"]             = _safe_int(row["hour"])
        row["day"]              = _safe_int(row["day"])
        row["month"]            = _safe_int(row["month"])
        row["is_weekend"]       = _safe_int(row["is_weekend"])
 
        # ── Thêm cột _extracted_at ──
        # Để sau này biết dòng này được load vào BQ lúc nào
        # Rất quan trọng khi debug: "sao ngày 15 data lại sai?"
        row["_extracted_at"] = datetime.utcnow().isoformat()
 
        return row

# ── Hàm helper (hàm phụ trợ) ──────────────────────────────────────
# Đặt ngoài class vì không cần dùng self, dùng được ở nhiều nơi
 
def _safe_float(value: str) -> float | None:
    """
    Chuyển string → float an toàn.
 
    float("5.0")  → 5.0       ✓
    float("")     → LỖI!      ✗  → hàm này trả về None thay vì lỗi
    float("abc")  → LỖI!      ✗  → hàm này trả về None thay vì lỗi
    """
    try:
        return float(value) if value else None
    except (ValueError, TypeError):
        return None
 
 
def _safe_int(value: str) -> int | None:
    """
    Chuyển string → int an toàn.
 
    int("9")   → 9       ✓
    int("")    → LỖI!   ✗  → hàm này trả về None thay vì lỗi
    int("abc") → LỖI!   ✗  → hàm này trả về None thay vì lỗi
    """
    try:
        return int(value) if value else None
    except (ValueError, TypeError):
        return None
    
    