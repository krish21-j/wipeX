use crate::common::dir_traversal::{DirTraversalBuilder, DirTraversalResult, ProgressData};
use crate::common::file_entry::FileEntry;
use crate::common::model::{ToolType, WorkContinueStatus};
use crate::common::tool_data::{CommonData, CommonToolData};
use crate::common::traits::*;
use crossbeam_channel::Sender;
use std::sync::atomic::AtomicBool;
use std::sync::Arc;

pub trait FileRecoveryTrait: CommonData {
    fn new() -> Self;
    fn find_recoverable_files(&mut self, stop_flag: &Arc<AtomicBool>, progress_sender: Option<&Sender<ProgressData>>) -> WorkContinueStatus;
    fn get_static_name(&self) -> &str;
    fn get_results(&self) -> &Vec<FileEntry>;
    fn get_results_mut(&mut self) -> &mut Vec<FileEntry>;
    fn set_stop_flag(&mut self, stop_flag: Arc<AtomicBool>);
    fn get_stop_flag(&self) -> &Arc<AtomicBool>;
}

