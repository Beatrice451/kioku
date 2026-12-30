use cxx_qt::Threading;
use cxx_qt_lib::QString;
#[cxx_qt::bridge]
mod ffi {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("meguri-srs/src/app.h");
        fn stage_image(source: &QString, crop: &QString) -> QString;
        fn local_url(path: &QString) -> QString;
        fn local_path(url: &QString) -> QString;
        fn launch(path: &QString) -> i32;
    }
    extern "RustQt" {
        #[qobject]
        #[qproperty(QString, scheme_json, cxx_name = "schemeJson")]
        type Backend = super::BackendRust;
        #[qinvokable]
        #[cxx_name = "systemPalette"]
        fn system_palette(self: Pin<&mut Backend>, light: bool, accent: &QString);
        #[qinvokable]
        #[cxx_name = "fileUrl"]
        fn file_url(self: &Backend, path: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "localPath"]
        fn local_path(self: &Backend, url: &QString) -> QString;
        #[qinvokable]
        #[cxx_name = "reloadPalette"]
        fn reload_palette(self: Pin<&mut Backend>);
        #[qinvokable]
        fn resources(self: &Backend, cancel: bool) -> QString;
        #[qinvokable]
        fn examples(self: &Backend, word: &QString, kana: &QString, meaning: &QString) -> QString;
        #[qinvokable]
        fn pronunciation(self: &Backend, word: &QString, kana: &QString) -> QString;
        #[qinvokable]
        fn kanji(self: &Backend, text: &QString, details: bool) -> QString;
        #[qinvokable]
        #[cxx_name = "stageImage"]
        fn stage_image_qt(self: &Backend, source: &QString, crop: &QString) -> QString;
        #[qinvokable]
        fn suggest(self: &Backend, text: &QString) -> QString;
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
pub struct BackendRust {
    scheme_json: QString,
}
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
    fn reload_palette(self: std::pin::Pin<&mut Self>) {
        let data = crate::theme::colours();
        // Keep the last good palette through partial writes.
        if data != serde_json::json!({}) {
            self.set_scheme_json(QString::from(data.to_string().as_str()));
        }
    }
    fn resources(&self, cancel: bool) -> QString {
        QString::from(crate::packs::progress(cancel).as_str())
    }
    fn examples(&self, word: &QString, kana: &QString, meaning: &QString) -> QString {
        let pairs =
            crate::dictionary::examples(&word.to_string(), &kana.to_string(), &meaning.to_string())
                .unwrap_or_else(|_| serde_json::json!([]));
        QString::from(pairs.to_string().as_str())
    }
    fn pronunciation(&self, word: &QString, kana: &QString) -> QString {
        let data = crate::dictionary::pronunciation(&word.to_string(), &kana.to_string())
            .unwrap_or_else(|_| serde_json::json!({}));
        QString::from(data.to_string().as_str())
    }
    fn kanji(&self, text: &QString, details: bool) -> QString {
        let data = crate::dictionary::kanji(&text.to_string(), details).unwrap_or_else(|_| {
            if details {
                serde_json::json!({})
            } else {
                serde_json::json!([])
            }
        });
        QString::from(data.to_string().as_str())
    }
    fn file_url(&self, path: &QString) -> QString {
        ffi::local_url(path)
    }
    fn local_path(&self, url: &QString) -> QString {
        ffi::local_path(url)
    }
    fn system_palette(self: std::pin::Pin<&mut Self>, light: bool, accent: &QString) {
        let data = crate::theme::system(light, &accent.to_string());
        self.set_scheme_json(QString::from(data.to_string().as_str()));
    }
    fn stage_image_qt(&self, source: &QString, crop: &QString) -> QString {
        ffi::stage_image(source, crop)
    }
    fn suggest(&self, text: &QString) -> QString {
        let data =
            crate::dictionary::lookup(&text.to_string()).unwrap_or_else(|_| serde_json::json!([]));
        QString::from(data.to_string().as_str())
    }
    fn request(&self, input: &QString) -> QString {
        QString::from(&crate::handle(&input.to_string())[..])
    }
}
pub fn run() -> i32 {
    let path = crate::theme::scheme_path().unwrap_or_default();
    ffi::launch(&QString::from(path.to_string_lossy().as_ref()))
}
#[test]
fn local_urls() {
    assert!(
        ffi::local_path(&QString::from("https://example.org/a.png"))
            .to_string()
            .is_empty()
    );
    #[cfg(windows)]
    {
        let unc = QString::from("//server/share/写真 #1.png");
        assert_eq!(
            ffi::local_path(&ffi::local_url(&unc)).to_string(),
            unc.to_string()
        );
    }
    let path = if cfg!(windows) {
        "C:/Карты #1/山 100%+.png"
    } else {
        "/Карты #1/山 100%+.png"
    };
    assert_eq!(
        ffi::local_path(&ffi::local_url(&QString::from(path))).to_string(),
        path
    );
}
