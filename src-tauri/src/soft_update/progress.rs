//! Windows' built-in cancelable download dialog. Quiet launches and CLI
//! checks never show a window. Failure to create the optional UI is harmless.
use crate::{Fail, Result};
use windows::{
    core::{w, HSTRING},
    Win32::{
        System::Com::{
            CoCreateInstance, CoInitializeEx, CoUninitialize, CLSCTX_INPROC_SERVER,
            COINIT_APARTMENTTHREADED,
        },
        UI::Shell::{CLSID_ProgressDialog, IProgressDialog, PROGDLG_AUTOTIME},
    },
};

pub struct Download {
    dialog: Option<IProgressDialog>,
    initialized: bool,
}

impl Download {
    pub fn new(show: bool, version: &str, size: u64) -> Self {
        let mut window = Self {
            dialog: None,
            initialized: false,
        };
        if !show {
            return window;
        }
        // SAFETY: the COM object is created, used and released on this thread.
        unsafe {
            if CoInitializeEx(None, COINIT_APARTMENTTHREADED).is_err() {
                return window;
            }
            window.initialized = true;
            let dialog: windows::core::Result<IProgressDialog> =
                CoCreateInstance(&CLSID_ProgressDialog, None, CLSCTX_INPROC_SERVER);
            if let Ok(dialog) = dialog {
                if dialog
                    .StartProgressDialog(None, None, PROGDLG_AUTOTIME, None)
                    .is_ok()
                {
                    let _ = dialog.SetTitle(w!("CapySwitch-Dev"));
                    let _ = dialog.SetLine(
                        1,
                        &HSTRING::from(format!("正在下载更新 / Updating  v{version}")),
                        false,
                        None,
                    );
                    let _ = dialog.SetLine(
                        2,
                        w!("取消可继续使用当前版本 / Cancel to keep this version"),
                        false,
                        None,
                    );
                    let _ = dialog.SetProgress64(0, size);
                    window.dialog = Some(dialog);
                }
            }
        }
        window
    }

    pub fn update(&self, received: u64, total: u64) -> Result<()> {
        if let Some(dialog) = &self.dialog {
            unsafe {
                if dialog.HasUserCancelled().as_bool() {
                    return Err(Fail::new("UPDATE_CANCELLED", "已取消更新。"));
                }
                let _ = dialog.SetProgress64(received, total);
            }
        }
        Ok(())
    }
}

impl Drop for Download {
    fn drop(&mut self) {
        unsafe {
            if let Some(dialog) = self.dialog.take() {
                let _ = dialog.StopProgressDialog();
            }
            if self.initialized {
                CoUninitialize();
            }
        }
    }
}
