use anyhow::Result;
use rayon::prelude::*;
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::fs;
use std::path::Path;
use walkdir::WalkDir;
use std::fs::OpenOptions;
use std::io::{Seek, SeekFrom, Write};
use rand::Rng;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FileInfo {
    pub path: String,
    pub size: u64,
    pub hash: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ScanResult {
    pub files: Vec<FileInfo>,
    pub duplicates: Vec<Vec<String>>,
    pub total_size: u64,
    pub duplicate_size: u64,
}

pub fn scan_duplicates(paths: Vec<String>, min_size: u64) -> Result<ScanResult> {
    let mut all_files = Vec::new();
    
    // Collect all files
    for path in paths {
        if let Ok(entries) = WalkDir::new(&path).into_iter().collect::<Result<Vec<_>, _>>() {
            for entry in entries {
                if entry.file_type().is_file() {
                    if let Ok(metadata) = entry.metadata() {
                        if metadata.len() >= min_size {
                            all_files.push(FileInfo {
                                path: entry.path().to_string_lossy().to_string(),
                                size: metadata.len(),
                                hash: None,
                            });
                        }
                    }
                }
            }
        }
    }
    
    // Calculate hashes for files of same size
    let size_groups: HashMap<u64, Vec<usize>> = all_files
        .iter()
        .enumerate()
        .fold(HashMap::new(), |mut acc, (i, file)| {
            acc.entry(file.size).or_insert_with(Vec::new).push(i);
            acc
        });
    
    let mut duplicates = Vec::new();
    let mut duplicate_size = 0;
    
    for (size, indices) in size_groups {
        if indices.len() > 1 {
            // Calculate hashes for files of same size
            let mut hash_groups: HashMap<String, Vec<usize>> = HashMap::new();
            
            for &i in &indices {
                if let Ok(hash) = calculate_file_hash(&all_files[i].path) {
                    hash_groups.entry(hash).or_insert_with(Vec::new).push(i);
                }
            }
            
            // Find actual duplicates
            for (_, duplicate_indices) in hash_groups {
                if duplicate_indices.len() > 1 {
                    let duplicate_paths: Vec<String> = duplicate_indices
                        .iter()
                        .map(|&i| all_files[i].path.clone())
                        .collect();
                    duplicates.push(duplicate_paths);
                    duplicate_size += size * (duplicate_indices.len() - 1) as u64;
                }
            }
        }
    }
    
    let total_size: u64 = all_files.iter().map(|f| f.size).sum();
    
    Ok(ScanResult {
        files: all_files,
        duplicates,
        total_size,
        duplicate_size,
    })
}

pub fn scan_big_files(paths: Vec<String>, count: usize) -> Result<Vec<FileInfo>> {
    let mut all_files = Vec::new();
    
    for path in paths {
        if let Ok(entries) = WalkDir::new(&path).into_iter().collect::<Result<Vec<_>, _>>() {
            for entry in entries {
                if entry.file_type().is_file() {
                    if let Ok(metadata) = entry.metadata() {
                        all_files.push(FileInfo {
                            path: entry.path().to_string_lossy().to_string(),
                            size: metadata.len(),
                            hash: None,
                        });
                    }
                }
            }
        }
    }
    
    // Sort by size descending and take top N
    all_files.sort_by(|a, b| b.size.cmp(&a.size));
    all_files.truncate(count);
    
    Ok(all_files)
}

fn calculate_file_hash(path: &str) -> Result<String> {
    use std::io::Read;
    
    let mut file = fs::File::open(path)?;
    let mut buffer = [0; 8192];
    let mut hasher = blake3::Hasher::new();
    
    loop {
        let bytes_read = file.read(&mut buffer)?;
        if bytes_read == 0 {
            break;
        }
        hasher.update(&buffer[..bytes_read]);
    }
    
    Ok(hasher.finalize().to_hex().to_string())
}

pub fn delete_files(paths: Vec<String>) -> Result<u64> {
    let mut deleted = 0;
    for path in paths {
        if fs::remove_file(&path).is_ok() {
            deleted += 1;
        }
    }
    Ok(deleted)
}

/// Securely deletes files by overwriting their data with random bytes
pub fn secure_delete_files(paths: Vec<String>, passes: u8) -> Result<u64> {
    let mut deleted = 0;
    for path in paths {
        if secure_delete_file(&path, passes).is_ok() {
            deleted += 1;
        }
    }
    Ok(deleted)
}

/// Securely deletes a single file by overwriting its data with random bytes
fn secure_delete_file(path: &str, passes: u8) -> Result<()> {
    let path = Path::new(path);
    
    if !path.exists() {
        return Err(anyhow::anyhow!("File does not exist: {}", path.display()));
    }

    let metadata = fs::metadata(path)?;
    
    if metadata.is_dir() {
        return Err(anyhow::anyhow!("Cannot securely delete directory: {}", path.display()));
    }

    let file_size = metadata.len();
    if file_size == 0 {
        // For empty files, just delete normally
        return fs::remove_file(path).map_err(|e| anyhow::anyhow!("Failed to delete empty file: {}", e));
    }

    // Open file for writing
    let mut file = OpenOptions::new()
        .write(true)
        .open(path)?;

    // Perform multiple overwrite passes
    for _pass in 1..=passes {
        // Seek to beginning
        file.seek(SeekFrom::Start(0))?;

        // Generate random data and write in chunks
        let mut rng = rand::thread_rng();
        let chunk_size = 64 * 1024; // 64KB chunks
        let mut remaining = file_size;
        let mut buffer = vec![0u8; chunk_size];

        while remaining > 0 {
            let write_size = std::cmp::min(chunk_size, remaining as usize);
            
            // Fill buffer with random data
            for i in 0..write_size {
                buffer[i] = rng.gen_range(0..=255);
            }

            // Write the random data
            file.write_all(&buffer[..write_size])?;

            remaining -= write_size as u64;
        }

        // Ensure data is written to disk
        file.sync_all()?;
    }

    // Close file and delete it
    drop(file);
    fs::remove_file(path)?;

    Ok(())
}

