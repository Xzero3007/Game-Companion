//! PoE 2's files and build pages for QML (the `Poe2Files` singleton): the
//! loot filter helper (src/poe2_filter.rs), builds taken over from a copied
//! link or a file, the cheat sheets' pictures and the class pictures
//! (src/poe2_files.rs). Everything that waits runs on a thread of its own.

use std::path::{Path, PathBuf};
use std::pin::Pin;

use cxx_qt::Threading;
use cxx_qt_lib::QString;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        type Poe2Files = super::Poe2FilesRust;

        /// Opens a build site's page in the person's browser (on a click).
        #[qinvokable]
        fn open_site(self: &Poe2Files, url: &QString) -> bool;

        /// Opens a build's own page in the browser (on a click); with a
        /// token, as an update the Brave extension answers.
        #[qinvokable]
        fn open_build_page(self: &Poe2Files, page: &QString, token: &QString) -> bool;

        /// Whether an address is a build's own page (kept with a build).
        #[qinvokable]
        fn build_page_ok(self: &Poe2Files, page: &QString) -> bool;

        /// What a copied text is: "code", "link" or "".
        #[qinvokable]
        fn kind_of(self: &Poe2Files, text: &QString) -> QString;

        /// Loads the build behind a copied link; `linked` answers.
        #[qinvokable]
        fn load_link(self: Pin<&mut Poe2Files>, link: &QString);

        /// The build's code, or why there is none.
        #[qsignal]
        fn linked(self: Pin<&mut Poe2Files>, code: QString, error: QString);

        /// The desktop's file dialog for a "build", "picture" or "filter";
        /// `picked` answers.
        #[qinvokable]
        fn pick(self: Pin<&mut Poe2Files>, kind: &QString);

        /// What was picked: a build's text, a picture's name among the
        /// sheets, a filter's path; both "" when the dialog was closed.
        #[qsignal]
        fn picked(self: Pin<&mut Poe2Files>, kind: QString, value: QString, error: QString);

        /// A sheet picture as a file URL ("" when it is gone).
        #[qinvokable]
        fn sheet(self: &Poe2Files, name: &QString) -> QString;

        /// A new sheet picture's name and path: "name\npath" ("" on failure).
        #[qinvokable]
        fn new_sheet(self: &Poe2Files) -> QString;

        #[qinvokable]
        fn drop_sheet(self: &Poe2Files, name: &QString);

        /// A class's picture as a file URL when it is kept, else "" and it
        /// is downloaded once (`art_ready` then; "" as URL when it failed).
        #[qinvokable]
        fn art(self: Pin<&mut Poe2Files>, who: &QString) -> QString;

        #[qsignal]
        fn art_ready(self: Pin<&mut Poe2Files>, who: QString, url: QString);

        /// The passive tree's pictures once they are kept: [{ url, w, h }]
        /// (JSON, sheets of tiles), else "" and they are downloaded once
        /// (`tree_art_ready` then).
        #[qinvokable]
        fn tree_art(self: Pin<&mut Poe2Files>) -> QString;

        #[qsignal]
        fn tree_art_ready(self: Pin<&mut Poe2Files>, sheets: QString);

        /// The loot filters there are (JSON, `filters_found`).
        #[qinvokable]
        fn find_filters(self: Pin<&mut Poe2Files>);

        #[qsignal]
        fn filters_found(self: Pin<&mut Poe2Files>, list: QString);

        /// What a filter does with an item, now and with a rule (JSON);
        /// `filter_viewed` answers with the same `run`.
        #[qinvokable]
        fn view_filter(self: Pin<&mut Poe2Files>, run: i32, path: &QString, item: &QString, rule: &QString);

        #[qsignal]
        fn filter_viewed(self: Pin<&mut Poe2Files>, run: i32, view: QString);

        /// Puts a rule into a filter, takes it out (`remove`), or undoes
        /// the last change (`rule` ""). `filter_changed` answers with the
        /// file changed, or why not.
        #[qinvokable]
        fn change_filter(self: Pin<&mut Poe2Files>, path: &QString, rule: &QString, remove: bool);

        #[qsignal]
        fn filter_changed(self: Pin<&mut Poe2Files>, path: QString, error: QString);
    }

    impl cxx_qt::Threading for Poe2Files {}
}

#[derive(Default)]
pub struct Poe2FilesRust {}

/// A file as a URL QML can show (its path percent-encoded).
fn url_of(path: &Path) -> QString {
    use std::os::unix::ffi::OsStrExt;
    let mut out = String::from("file://");
    for b in path.as_os_str().as_bytes() {
        if b.is_ascii_alphanumeric() || b"/._-~".contains(b) {
            out.push(*b as char);
        } else {
            out.push_str(&format!("%{b:02X}"));
        }
    }
    QString::from(&out)
}

/// Runs `work` on its own thread and hands its result to the object.
fn later<T: Send + 'static>(
    obj: Pin<&mut qobject::Poe2Files>,
    work: impl FnOnce() -> T + Send + 'static,
    then: impl FnOnce(Pin<&mut qobject::Poe2Files>, T) + Send + 'static,
) {
    let thread = obj.qt_thread();
    let _ = std::thread::Builder::new().name("poe2-files".into()).spawn(move || {
        let result = work();
        let _ = thread.queue(move |obj| then(obj, result));
    });
}

fn tree_sheets() -> String {
    crate::tree_art::kept().map_or_else(String::new, |list| {
        let list: Vec<_> = list.iter().map(|(p, w, h)| serde_json::json!({ "url": url_of(p).to_string(), "w": w, "h": h })).collect();
        serde_json::Value::from(list).to_string()
    })
}

impl qobject::Poe2Files {
    fn open_site(&self, url: &QString) -> bool {
        crate::poe2_files::open_site(&url.to_string()).is_ok()
    }

    fn open_build_page(&self, page: &QString, token: &QString) -> bool {
        let result = crate::poe2_files::open_build_page(&page.to_string(), &token.to_string());
        crate::log::write("poe2", &format!("a build's page opened{}: {result:?}", if token.is_empty() { "" } else { " for an update" }));
        result.is_ok()
    }

    fn build_page_ok(&self, page: &QString) -> bool {
        crate::poe2_files::build_page_ok(&page.to_string())
    }

    fn kind_of(&self, text: &QString) -> QString {
        QString::from(crate::poe2_files::kind_of(&text.to_string()))
    }

    fn load_link(self: Pin<&mut Self>, link: &QString) {
        let link = link.to_string();
        later(
            self,
            move || crate::poe2_files::load_link(&link),
            |obj, r| {
                let (code, error) = match r {
                    Ok(c) => (c, String::new()),
                    Err(e) => (String::new(), e),
                };
                // Never the link itself.
                crate::log::write("poe2", if error.is_empty() { "a copied link's build was loaded" } else { "a copied link gave no build" });
                obj.linked(QString::from(&code), QString::from(&error));
            },
        );
    }

    fn pick(self: Pin<&mut Self>, kind: &QString) {
        let what = kind.to_string();
        let work = {
            let what = what.clone();
            move || -> Result<String, String> {
                let Some(path) = crate::poe2_files::pick(&what)? else { return Ok(String::new()) };
                match what.as_str() {
                    "build" => String::from_utf8(crate::poe2_files::read("build", &path)?).map_err(|_| "This is not a build file.".into()),
                    "picture" => crate::poe2_files::keep_sheet(&path),
                    _ => Ok(path.to_string_lossy().to_string()),
                }
            }
        };
        later(self, work, move |obj, r| {
            let (value, error) = match r {
                Ok(v) => (v, String::new()),
                Err(e) => (String::new(), e),
            };
            obj.picked(QString::from(&what), QString::from(&value), QString::from(&error));
        });
    }

    fn sheet(&self, name: &QString) -> QString {
        crate::poe2_files::sheet_file(&name.to_string()).map_or_else(QString::default, |p| url_of(&p))
    }

    fn new_sheet(&self) -> QString {
        crate::poe2_files::new_sheet().map_or_else(QString::default, |(name, path)| QString::from(&format!("{name}\n{}", path.display())))
    }

    fn drop_sheet(&self, name: &QString) {
        crate::poe2_files::drop_sheet(&name.to_string());
    }

    fn art(self: Pin<&mut Self>, who: &QString) -> QString {
        let class = who.to_string();
        if let Some(path) = crate::poe2_files::art_file(&class) {
            return url_of(&path);
        }
        let name = class.clone();
        later(
            self,
            move || crate::poe2_files::fetch_art(&class),
            move |obj, r| {
                if let Err(e) = &r {
                    crate::log::write("poe2", &format!("class picture: {e}"));
                }
                let url = r.map_or_else(|_| QString::default(), |p| url_of(&p));
                obj.art_ready(QString::from(&name), url);
            },
        );
        QString::default()
    }

    fn tree_art(self: Pin<&mut Self>) -> QString {
        let sheets = tree_sheets();
        if sheets.is_empty() {
            later(self, crate::tree_art::fetch, |obj, r| {
                if let Err(e) = &r {
                    crate::log::write("poe2", &format!("tree pictures: {e}"));
                }
                obj.tree_art_ready(QString::from(&tree_sheets()));
            });
        }
        QString::from(&sheets)
    }

    fn find_filters(self: Pin<&mut Self>) {
        later(self, crate::poe2_filter::files, |obj, list| {
            let text = serde_json::to_string(&list).unwrap_or_else(|_| "[]".into());
            obj.filters_found(QString::from(&text));
        });
    }

    fn view_filter(self: Pin<&mut Self>, run: i32, path: &QString, item: &QString, rule: &QString) {
        let path = PathBuf::from(path.to_string());
        let read = |t: &QString| serde_json::from_str::<serde_json::Value>(&t.to_string()).unwrap_or_default();
        let (item, rule) = (read(item), read(rule));
        later(self, move || crate::poe2_filter::view(&path, &item, &rule).to_string(), move |obj, v| obj.filter_viewed(run, QString::from(&v)));
    }

    fn change_filter(self: Pin<&mut Self>, path: &QString, rule: &QString, remove: bool) {
        let path = PathBuf::from(path.to_string());
        let rule = rule.to_string();
        let work = move || -> Result<PathBuf, String> {
            if rule.is_empty() {
                crate::poe2_filter::undo(&path)?;
                return Ok(path);
            }
            let rule: crate::poe2_filter::Rule = serde_json::from_str(&rule).map_err(|_| "The rule could not be read.")?;
            crate::poe2_filter::change(&path, &rule, remove)
        };
        later(self, work, |obj, r| {
            let (path, error) = match r {
                Ok(p) => (p.to_string_lossy().to_string(), String::new()),
                Err(e) => (String::new(), e),
            };
            crate::log::write("poe2", &if error.is_empty() { "loot filter changed".to_string() } else { format!("loot filter not changed: {error}") });
            obj.filter_changed(QString::from(&path), QString::from(&error));
        });
    }
}
