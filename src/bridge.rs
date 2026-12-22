use cxx_qt::Threading;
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
        #[qinvokable]
        fn submit(self: &Backend, token: i32, input: &QString);
        #[qsignal]
        fn completed(self: Pin<&mut Backend>, token: i32, output: QString);
    }
    impl cxx_qt::Threading for Backend {}
}
#[derive(Default)]
pub struct BackendRust;
impl ffi::Backend {
    fn submit(&self, token: i32, input: &QString) {
        let qt = self.qt_thread();
        let input = input.to_string();
        std::thread::spawn(move || {
            let result = crate::handle(&input);
            let _ =
                qt.queue(move |backend| backend.completed(token, QString::from(result.as_str())));
        });
    }
    fn request(&self, input: &QString) -> QString {
        QString::from(&crate::handle(&input.to_string())[..])
    }
}
pub fn run() -> i32 {
    ffi::launch()
}
