use cxx_qt_lib::QString;
#[cxx_qt::bridge]
mod ffi {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("kioku/src/app.h");
        fn launch() -> i32;
    }
    extern "RustQt" {
        #[qobject]
        type Backend = super::BackendRust;
        #[qinvokable]
        fn request(self: &Backend, input: &QString) -> QString;
    }
}
#[derive(Default)]
pub struct BackendRust;
impl ffi::Backend {
    fn request(&self, input: &QString) -> QString {
        QString::from(&crate::handle(&input.to_string())[..])
    }
}
pub fn run() -> i32 {
    ffi::launch()
}
