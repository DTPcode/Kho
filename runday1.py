import logging
import sys
from pathlib import Path

#import 2 class load và extract

from ingestion.extractors.csv_extractor import rideshare_data_extractor
from ingestion.loaders.bigquery_loader import BigQueryLoader

Path("logs").mkdir(exist_ok=True)

logging.basicConfig(
    level=logging.INFO, 
    format="%(asctime)s - %(levelname)s - %(message)s",
    handlers=[
        logging.FileHandler("logs/runday1.log"), # Lưu vào file log
        logging.StreamHandler(sys.stdout) #in ra màn hình
    ]
)

    

logger = logging.getLogger(__name__)

#đường dẫn data
csv_file_path = 'data/rideshare_kaggle.csv'
#Tên data trong BigQuery
BQ_DATASET = 'raw_kho'
#Tên table trong BigQuery
BQ_TABLE = 'rideshare_data'
def main():
    logger.info("Starting data pipeline")
    logger.info("=" * 10)
    
    logger.info(f"\n/Extracting data from CSV: {csv_file_path}")
    if not Path(csv_file_path).exists():
        logger.error(f"Không tìm thấy file: {csv_file_path}")
        logger.error("Hãy kiểm tra lại đường dẫn trong CSV_FILE_PATH")
        sys.exit(1) #out chương trình báo lỗi 1
        
    logger.info(f"\nĐã tìm thấy file: {csv_file_path}")
    
    extractor = rideshare_data_extractor(
    file_path = csv_file_path,
    batch_size = 50000
    )
    
    loader = BigQueryLoader(
    project_id = "warehouse-490402",
    dataset_id="rawdata_1",
    table_id="rideshare_data"
    )
#Tạo bảng Bigquery nếu chưa tồn tại
    logger.info(f"\nTạo bảng BigQuery nếu chưa tồn tại: {loader.project_id}.{loader.dataset_id}.{loader.table_id}")
    loader.create_table_if_not_exists()
    
    logger.info(f"\nBắt đầu extract và load dữ liệu theo batch")
    logger.info(" 1 dấu chấm (.) = 1 batch đã được load thành công")
    total_loaded = 0
    for batch in extractor.extract():
        # extractor.extract() yield từng batch
        # Vòng lặp này chạy cho đến khi hết file CSV
        rows_loaded = loader.load(batch)
        total_loaded += rows_loaded
        print(".", end="", flush=True) # In dấu chấm cho mỗi batch đã load thành công
    print() # Xuống dòng sau khi hoàn thành
    
    #verify
    logger.info("\nKiểm tra kết quả load dữ liệu")
    bq_count = loader.get_row_count()
    csv_total = extractor.get_total_rows()
    
    logger.info(f"  Rows trong CSV    : {csv_total:,}")
    logger.info(f"  Rows trong BigQuery: {bq_count:,}")
    logger.info(f"  Rows đã load      : {total_loaded:,}")
 
    if bq_count >= total_loaded:
        logger.info("\n✅ THÀNH CÔNG! Data đã lên BigQuery.")
        logger.info(f"   Vào console.cloud.google.com → BigQuery")
        logger.info(f"   → {loader.project_id} → {loader.dataset_id} → {loader.table_id}")
        logger.info(f"   → Chạy: SELECT * FROM `{loader.project_id}.{loader.dataset_id}.{loader.table_id}` LIMIT 10")
    else:
        logger.warning(f"\n⚠️  Số rows không khớp! Kiểm tra lại logs.")

# ── Entry point ───────────────────────────────────────────────────
# Đây là cú pháp chuẩn Python:
# "Nếu file này được chạy trực tiếp (không phải import) → gọi main()"
if __name__ == "__main__":
    # Tạo folder logs nếu chưa có
    Path("logs").mkdir(exist_ok=True)
    main()
