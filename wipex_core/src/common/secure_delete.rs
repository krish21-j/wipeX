use std::fs::OpenOptions;
use std::io::{Seek, SeekFrom, Write};
use std::path::Path;
use rand::Rng;

/// Securely deletes a file by overwriting its data with random bytes
/// 
/// # Arguments
/// * `path` - Path to the file to securely delete
/// * `passes` - Number of overwrite passes (1, 3, or 7)
/// 
/// # Returns
/// * `Ok(())` if successful
/// * `Err(String)` with error message if failed
pub fn secure_delete_file(path: &Path, passes: u8) -> Result<(), String> {
    if !path.exists() {
        return Err(format!("File does not exist: {}", path.to_string_lossy()));
    }

    let metadata = std::fs::metadata(path)
        .map_err(|e| format!("Failed to get file metadata: {}", e))?;
    
    if metadata.is_dir() {
        return Err(format!("Cannot securely delete directory: {}", path.to_string_lossy()));
    }

    let file_size = metadata.len();
    if file_size == 0 {
        // For empty files, just delete normally
        return std::fs::remove_file(path)
            .map_err(|e| format!("Failed to delete empty file: {}", e));
    }

    // Open file for writing
    let mut file = OpenOptions::new()
        .write(true)
        .open(path)
        .map_err(|e| format!("Failed to open file for secure deletion: {}", e))?;

    // Perform multiple overwrite passes
    for pass in 1..=passes {
        // Seek to beginning
        file.seek(SeekFrom::Start(0))
            .map_err(|e| format!("Failed to seek to beginning (pass {}): {}", pass, e))?;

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
            file.write_all(&buffer[..write_size])
                .map_err(|e| format!("Failed to write random data (pass {}, chunk): {}", pass, e))?;

            remaining -= write_size as u64;
        }

        // Ensure data is written to disk
        file.sync_all()
            .map_err(|e| format!("Failed to sync data to disk (pass {}): {}", pass, e))?;
    }

    // Close file and delete it
    drop(file);
    std::fs::remove_file(path)
        .map_err(|e| format!("Failed to delete file after secure overwrite: {}", e))?;

    Ok(())
}

/// Determines the number of overwrite passes based on DeleteMethod
pub fn get_secure_delete_passes(method: crate::common::tool_data::DeleteMethod) -> Option<u8> {
    match method {
        crate::common::tool_data::DeleteMethod::SecureDelete1 => Some(1),
        crate::common::tool_data::DeleteMethod::SecureDelete3 => Some(3),
        crate::common::tool_data::DeleteMethod::SecureDelete7 => Some(7),
        _ => None,
    }
}
