"""
╔══════════════════════════════════════════════════════════════════╗
║  FILE: ingestion/loaders/bigquery_loader.py                     ║
║  LÀM GÌ: Nhận data từ Extractor → đẩy vào BigQuery             ║
║  KHÔNG làm: đọc file, clean data, transform                     ║
╚══════════════════════════════════════════════════════════════════╝
 
LOADER là gì?
─────────────
Nếu Extractor là người đưa thư lấy thư từ bưu điện,
thì Loader là người giao thư đến địa chỉ (BigQuery).
"""
import logging
from google.cloud import bigquery

logger = logging.getLogger(__name__)

RAW_SCHEMA = [
    # ── Định danh ──
    bigquery.SchemaField("id",                "STRING",  description="Mã chuyến đi UUID"),
    bigquery.SchemaField("timestamp",         "INT64",   description="Unix timestamp"),
    bigquery.SchemaField("datetime",          "STRING",  description="Chuỗi ngày giờ gốc từ CSV"),
 
    # ── Thời gian ──
    bigquery.SchemaField("hour",              "INT64",   description="Giờ trong ngày 0-23"),
    bigquery.SchemaField("day",               "INT64",   description="Ngày trong tháng 1-31"),
    bigquery.SchemaField("month",             "INT64",   description="Tháng 1-12"),
 
    # ── Địa điểm ──
    bigquery.SchemaField("source",            "STRING",  description="Điểm đón"),
    bigquery.SchemaField("destination",       "STRING",  description="Điểm đến"),
 
    # ── Dịch vụ ──
    bigquery.SchemaField("cab_type",          "STRING",  description="Hãng xe: Lyft hoặc Uber"),
    bigquery.SchemaField("name",              "STRING",  description="Loại dịch vụ: Shared, Lux..."),
    bigquery.SchemaField("product_id",        "STRING",  description="Mã sản phẩm nội bộ"),
 
    # ── Thời tiết text ──
    # Cả 3 cột cần thiết để dim_weather tính is_snow chính xác
    bigquery.SchemaField("short_summary",    "STRING",  description="Tóm tắt thời tiết ngắn"),
    bigquery.SchemaField("long_summary",     "STRING",  description="Mô tả thời tiết đầy đủ — dùng cho is_snow"),
    bigquery.SchemaField("icon",             "STRING",  description="Icon thời tiết API — dùng cho is_snow"),
 
    # ── Thời tiết số ──
    bigquery.SchemaField("temperature",      "FLOAT64", description="Nhiệt độ Fahrenheit"),
    bigquery.SchemaField("precipIntensity",  "FLOAT64", description="Cường độ mưa/tuyết"),
    bigquery.SchemaField("precipProbability","FLOAT64", description="Xác suất mưa 0-1"),
    
    
    # ── Measures ──
    bigquery.SchemaField("price",             "FLOAT64", description="Giá chuyến đi USD"),
    bigquery.SchemaField("distance",          "FLOAT64", description="Quãng đường miles"),
    bigquery.SchemaField("surge_multiplier",  "FLOAT64", description="Hệ số tăng giá 1.0-3.0"),
 
    # ── Bổ sung ──
    bigquery.SchemaField("is_weekend",        "INT64",   description="Cuối tuần: 1=có, 0=không"),
    bigquery.SchemaField("_extracted_at",     "STRING",  description="Thời điểm load vào BQ"),
]

class BigQueryLoader:
    
    def __init__(self, project_id: str, dataset_id: str, table_id: str):
        """
        Khởi tạo loader với thông tin kết nối BigQuery.
 
        project_id : ID của Google Cloud Project bạn tạo trên GCP
        dataset_id : Tên dataset trong BigQuery (giống như schema trong DB)
        table_id   : Tên bảng trong dataset
        """
        self.project_id = "warehouse-490402"
        self.dataset_id = "rawdata_1"
        self.table_id   = "rideshare_data"
 
        # Tạo kết nối BigQuery
        # Lần đầu chạy cần: gcloud auth application-default login
        self.client = bigquery.Client(project=project_id)
 
        # Full table reference: project.dataset.table
        self.full_table_id = f"{project_id}.{dataset_id}.{table_id}"
 
        logger.info(f"Loader sẵn sàng → {self.full_table_id}")
 
    def create_table_if_not_exists(self):
        """
        Tạo bảng trong BigQuery nếu chưa có.
        Nếu đã có rồi → không làm gì cả (không xóa data).
 
        Chỉ cần gọi hàm này 1 lần trước khi load.
        Lần sau pipeline chạy lại → bảng đã có → bỏ qua.
        """
        dataset_ref = bigquery.Dataset(f"{self.project_id}.{self.dataset_id}")
        try:
            self.client.get_dataset(dataset_ref)
        except Exception:
            # Dataset chưa có → tạo mới
            self.client.create_dataset(dataset_ref)
            logger.info(f"Đã tạo dataset: {self.dataset_id}")
 
        table_ref = bigquery.Table(self.full_table_id, schema=RAW_SCHEMA)
        try:
            self.client.get_table(self.full_table_id)
            logger.info(f"Bảng đã tồn tại: {self.full_table_id}")
        except Exception:
            # Bảng chưa có → tạo mới
            self.client.create_table(table_ref)
            logger.info(f"Đã tạo bảng mới: {self.full_table_id}")
 
    def load(self, rows: list[dict]) -> int:
        """
        Load 1 batch rows vào BigQuery.
 
        WRITE_APPEND nghĩa là gì?
        ─────────────────────────
        WRITE_APPEND  = thêm vào cuối bảng (không xóa data cũ)
        WRITE_TRUNCATE = xóa hết rồi ghi lại từ đầu
        WRITE_EMPTY   = chỉ ghi nếu bảng đang trống
 
        Dùng WRITE_APPEND vì:
        - File CSV 360,000 dòng đọc theo batch → mỗi batch append vào
        - Không muốn xóa data cũ mỗi lần load
 
        Trả về: số rows đã load thành công
        """
        if not rows:
            return 0
 
        job_config = bigquery.LoadJobConfig(
            schema          = RAW_SCHEMA,
            write_disposition = bigquery.WriteDisposition.WRITE_APPEND,
            # source_format: rows là list[dict] → dùng NEWLINE_DELIMITED_JSON
            source_format   = bigquery.SourceFormat.NEWLINE_DELIMITED_JSON,
        )
 
        # Gửi data lên BigQuery
        job = self.client.load_table_from_json(
            rows,
            self.full_table_id,
            job_config=job_config
        )
        job.result()  # Chờ job hoàn thành (blocking)
 
        if job.errors:
            logger.error(f"Lỗi khi load: {job.errors}")
            raise Exception(f"BigQuery load lỗi: {job.errors}")
 
        logger.info(f"  Đã load {len(rows):,} rows vào {self.full_table_id}")
        return len(rows)
 
    def get_row_count(self) -> int:
        """Đếm số rows hiện có trong bảng — dùng để verify sau khi load."""
        query  = f"SELECT COUNT(*) as cnt FROM `{self.full_table_id}`"
        result = self.client.query(query).result()
        return list(result)[0].cnt