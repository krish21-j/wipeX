use crate::common::dir_traversal::{DirTraversalBuilder, DirTraversalResult, ProgressData};
use crate::common::file_entry::FileEntry;
use crate::common::model::{ToolType, WorkContinueStatus};
use crate::common::tool_data::{CommonData, CommonToolData};
use crate::common::traits::*;
use crate::tools::comprehensive_scan::traits::ComprehensiveScanTrait;
use crossbeam_channel::Sender;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::path::Path;
use std::sync::atomic::AtomicBool;
use std::sync::Arc;

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct ComprehensiveScanParams {
    pub min_file_size: u64,
    pub max_file_size: u64,
    pub scan_deleted_files: bool,
    pub scan_raw_disk: bool,
    pub include_system_files: bool,
}

impl Default for ComprehensiveScanParams {
    fn default() -> Self {
        Self {
            min_file_size: 0,
            max_file_size: u64::MAX,
            scan_deleted_files: true,
            scan_raw_disk: false,
            include_system_files: false,
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct FileCategory {
    pub name: String,
    pub files: Vec<FileEntry>,
    pub total_size: u64,
    pub count: usize,
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct Info {
    pub total_files_scanned: usize,
    pub total_size: u64,
    pub scan_duration: u64,
    pub categories_count: usize,
    pub deleted_files_count: usize,
    pub recoverable_files_count: usize,
}

impl Default for Info {
    fn default() -> Self {
        Self {
            total_files_scanned: 0,
            total_size: 0,
            scan_duration: 0,
            categories_count: 0,
            deleted_files_count: 0,
            recoverable_files_count: 0,
        }
    }
}

#[derive(Clone, Debug, Serialize, Deserialize)]
pub struct ComprehensiveScanResult {
    pub categories: Vec<FileCategory>,
    pub deleted_files: Vec<FileEntry>,
    pub recoverable_files: Vec<FileEntry>,
    pub total_files_scanned: usize,
    pub total_size: u64,
    pub scan_duration: u64,
}

pub struct ComprehensiveScan {
    pub common_data: CommonToolData,
    pub information: Info,
    pub params: ComprehensiveScanParams,
    pub result: ComprehensiveScanResult,
}

impl CommonData for ComprehensiveScan {
    type Info = Info;
    type Parameters = ComprehensiveScanParams;

    fn get_information(&self) -> Self::Info {
        self.information.clone()
    }

    fn get_params(&self) -> Self::Parameters {
        self.params.clone()
    }

    fn get_cd(&self) -> &CommonToolData {
        &self.common_data
    }

    fn get_cd_mut(&mut self) -> &mut CommonToolData {
        &mut self.common_data
    }

    fn found_any_broken_files(&self) -> bool {
        false // Comprehensive scan doesn't check for broken files
    }
}

impl ComprehensiveScanTrait for ComprehensiveScan {
    fn new() -> Self {
        Self {
            common_data: CommonToolData::new(ToolType::ComprehensiveScan),
            information: Info::default(),
            params: ComprehensiveScanParams::default(),
            result: ComprehensiveScanResult {
                categories: Vec::new(),
                deleted_files: Vec::new(),
                recoverable_files: Vec::new(),
                total_files_scanned: 0,
                total_size: 0,
                scan_duration: 0,
            },
        }
    }

    fn find_files(&mut self, stop_flag: &Arc<AtomicBool>, progress_sender: Option<&Sender<ProgressData>>) -> WorkContinueStatus {
        let start_time = std::time::Instant::now();
        
        // Scan regular files
        let result = DirTraversalBuilder::new()
            .common_data(&self.common_data)
            .stop_flag(stop_flag)
            .progress_sender(progress_sender)
            .build()
            .run();

        match result {
            DirTraversalResult::SuccessFiles { file_entries, warnings } => {
                self.get_text_messages_mut().warnings.extend(warnings);
                
                // Categorize files
                let categorized_files = self.categorize_files(&file_entries);
                self.result.categories = categorized_files;
                self.result.total_files_scanned = file_entries.len();
                self.result.total_size = file_entries.iter().map(|f| f.size).sum();
                
                // Update information
                self.information.total_files_scanned = file_entries.len();
                self.information.total_size = file_entries.iter().map(|f| f.size).sum();
                self.information.categories_count = categorized_files.len();
                
                // Scan for deleted files if enabled
                if self.params.scan_deleted_files {
                    self.scan_deleted_files();
                }
                
                // Scan for recoverable files
                self.scan_recoverable_files();
                
                self.result.scan_duration = start_time.elapsed().as_secs();
                self.information.scan_duration = self.result.scan_duration;
                
                WorkContinueStatus::Continue
            }
            DirTraversalResult::SuccessFolders { folder_entries: _, warnings } => {
                self.get_text_messages_mut().warnings.extend(warnings);
                // Handle folder-only results if needed
                WorkContinueStatus::Continue
            }
            DirTraversalResult::Stopped => {
                WorkContinueStatus::Stop
            }
        }
    }

    fn get_static_name(&self) -> &str {
        "ComprehensiveScan"
    }

    fn get_results(&self) -> &Vec<FileEntry> {
        // For comprehensive scan, we don't store results in the common data
        // Instead, we return an empty vector as this method is used by the base trait
        &Vec::new()
    }

    fn get_results_mut(&mut self) -> &mut Vec<FileEntry> {
        // For comprehensive scan, we don't store results in the common data
        // Instead, we return a mutable reference to an empty vector
        &mut Vec::new()
    }

    fn set_stop_flag(&mut self, stop_flag: Arc<AtomicBool>) {
        // Stop flag is handled by the CommonToolData
        // This method is not needed for comprehensive scan
    }

    fn get_stop_flag(&self) -> &Arc<AtomicBool> {
        // Stop flag is handled by the CommonToolData
        // This method is not needed for comprehensive scan
        &Arc::new(AtomicBool::new(false))
    }
}

impl ComprehensiveScan {
    fn categorize_files(&self, files: &[FileEntry]) -> Vec<FileCategory> {
        let mut categories: HashMap<String, Vec<FileEntry>> = HashMap::new();
        
        for file in files {
            let category = self.get_file_category(file);
            categories.entry(category).or_insert_with(Vec::new).push(file.clone());
        }
        
        categories
            .into_iter()
            .map(|(name, files)| {
                let total_size = files.iter().map(|f| f.size).sum();
                let count = files.len();
                FileCategory {
                    name,
                    files,
                    total_size,
                    count,
                }
            })
            .collect()
    }
    
    fn get_file_category(&self, file: &FileEntry) -> String {
        let extension = Path::new(&file.path)
            .extension()
            .and_then(|ext| ext.to_str())
            .unwrap_or("")
            .to_lowercase();
        
        match extension.as_str() {
            // Images
            "jpg" | "jpeg" | "png" | "gif" | "bmp" | "tiff" | "tif" | "webp" | "svg" | "ico" | "raw" | "cr2" | "nef" | "arw" | "dng" => "Images",
            // Videos
            "mp4" | "avi" | "mkv" | "mov" | "wmv" | "flv" | "webm" | "m4v" | "3gp" | "mpg" | "mpeg" => "Videos",
            // Audio
            "mp3" | "wav" | "flac" | "aac" | "ogg" | "wma" | "m4a" | "opus" => "Audio",
            // Documents
            "pdf" | "doc" | "docx" | "txt" | "rtf" | "odt" | "pages" | "xls" | "xlsx" | "ppt" | "pptx" | "odp" | "ods" => "Documents",
            // Archives
            "zip" | "rar" | "7z" | "tar" | "gz" | "bz2" | "xz" | "cab" | "iso" => "Archives",
            // Executables
            "exe" | "msi" | "deb" | "rpm" | "dmg" | "pkg" | "app" | "bin" => "Executables",
            // Code
            "js" | "ts" | "py" | "java" | "cpp" | "c" | "h" | "cs" | "php" | "rb" | "go" | "rs" | "swift" | "kt" | "dart" => "Code",
            // Fonts
            "ttf" | "otf" | "woff" | "woff2" | "eot" => "Fonts",
            // Databases
            "db" | "sqlite" | "sqlite3" | "mdb" | "accdb" => "Databases",
            // System files
            "sys" | "dll" | "so" | "dylib" | "ini" | "cfg" | "conf" | "log" => "System Files",
            // Empty or very small files
            _ if file.size == 0 => "Empty Files",
            _ if file.size < 1024 => "Small Files (< 1KB)",
            _ => "Other Files",
        }
    }
    
    fn scan_deleted_files(&mut self) {
        // This would implement scanning for deleted files
        // For now, we'll create a placeholder implementation
        // In a real implementation, this would scan unallocated disk space
        // and look for file signatures
        
        // Placeholder: Look for files in common deleted file locations
        let deleted_locations = vec![
            "/.Trash",
            "/.local/share/Trash",
            "/$Recycle.Bin",
            "/System Volume Information",
        ];
        
        for location in deleted_locations {
            if Path::new(location).exists() {
                // Scan for deleted files in these locations
                // This is a simplified implementation
            }
        }
    }
    
    fn scan_recoverable_files(&mut self) {
        // This would implement scanning for recoverable files
        // by analyzing raw disk sectors and looking for file signatures
        
        // Common file signatures to look for:
        let file_signatures = vec![
            (b"\xFF\xD8\xFF", "JPEG"), // JPEG
            (b"\x89PNG\r\n\x1a\n", "PNG"), // PNG
            (b"GIF87a", "GIF"), // GIF
            (b"GIF89a", "GIF"), // GIF
            (b"RIFF", "AVI/WAV"), // AVI/WAV
            (b"PK\x03\x04", "ZIP"), // ZIP
            (b"PDF", "PDF"), // PDF
            (b"\x00\x00\x01\x00", "ICO"), // ICO
        ];
        
        // In a real implementation, this would:
        // 1. Read raw disk sectors
        // 2. Search for file signatures
        // 3. Attempt to recover file headers and data
        // 4. Validate recovered files
        
        // For now, this is a placeholder
    }
    
    pub fn get_params(&self) -> &ComprehensiveScanParams {
        &self.params
    }
    
    pub fn set_params(&mut self, params: ComprehensiveScanParams) {
        self.params = params;
    }
    
    pub fn get_result(&self) -> &ComprehensiveScanResult {
        &self.result
    }
}
