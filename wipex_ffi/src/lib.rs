mod frb_generated; /* AUTO INJECTED BY flutter_rust_bridge. This line may not be accurate, and you can change it according to your needs. */
use flutter_rust_bridge::frb;
use serde::{Deserialize, Serialize};
use wipex_core_mobile::{scan_duplicates, scan_big_files, delete_files, secure_delete_files};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScanRequest {
    pub roots: Vec<String>,
    pub task: String,
    pub min_size_bytes: u64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScanItem {
    pub path: String,
    pub size: u64,
    pub group_id: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScanResult {
    pub items: Vec<ScanItem>,
    pub summary: String,
    pub duplicates: Vec<Vec<String>>,
    pub total_size: u64,
    pub duplicate_size: u64,
}

#[frb]
pub fn wipex_version() -> String {
    "wipeX 0.1.0".to_string()
}

#[frb]
pub async fn run_scan(request: ScanRequest) -> anyhow::Result<ScanResult> {
    match request.task.as_str() {
        "duplicates" => {
            let result = scan_duplicates(request.roots, request.min_size_bytes)?;
            let items: Vec<ScanItem> = result.files.into_iter().map(|f| ScanItem {
                path: f.path,
                size: f.size,
                group_id: None,
            }).collect();
            
            Ok(ScanResult {
                items,
                summary: format!("Found {} duplicate groups, {} bytes can be freed", 
                    result.duplicates.len(), result.duplicate_size),
                duplicates: result.duplicates,
                total_size: result.total_size,
                duplicate_size: result.duplicate_size,
            })
        }
        "big_files" => {
            let files = scan_big_files(request.roots, 50)?; // Top 50 biggest files
            let items: Vec<ScanItem> = files.into_iter().map(|f| ScanItem {
                path: f.path,
                size: f.size,
                group_id: None,
            }).collect();
            
            let total_size: u64 = items.iter().map(|i| i.size).sum();
            let item_count = items.len();
            Ok(ScanResult {
                items,
                summary: format!("Found {} largest files, total size: {} bytes", 
                    item_count, total_size),
                duplicates: Vec::new(),
                total_size,
                duplicate_size: 0,
            })
        }
        _ => {
            Ok(ScanResult {
                items: Vec::new(),
                summary: "Unknown task".to_string(),
                duplicates: Vec::new(),
                total_size: 0,
                duplicate_size: 0,
            })
        }
    }
}

#[frb]
pub fn delete_items(paths: Vec<String>) -> anyhow::Result<u64> {
    delete_files(paths)
}

#[frb]
pub fn secure_delete_items(paths: Vec<String>, passes: u8) -> anyhow::Result<u64> {
    secure_delete_files(paths, passes)
}

// Progress streaming removed for now - FRB v2 API may be different


