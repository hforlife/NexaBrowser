//! Moteur de blocage de NexaBrowser.
//!
//! Enveloppe C minimale autour d'`adblock-rust` (le moteur de Brave, qui lit
//! la syntaxe des listes EasyList et uBlock Origin), appelée depuis Dart par
//! FFI (`lib/services/adblock/native/adblock_ffi.dart`).
//!
//! Règles de l'interface :
//! - les chaînes entrent et sortent en UTF-8 terminé par un zéro ;
//! - toute chaîne ou tout tampon rendu par ce module doit être libéré par
//!   `nexa_string_free` / `nexa_bytes_free` ;
//! - un moteur n'est utilisé que par un fil à la fois (l'appelant garantit
//!   qu'il n'y a pas d'appels simultanés sur le même moteur).

use std::collections::HashSet;
use std::ffi::{c_char, CStr, CString};
use std::ptr;
use std::slice;

use adblock::lists::{FilterFormat, FilterSet, ParseOptions};
use adblock::request::Request;
use adblock::Engine;

/// Listes en cours d'assemblage, avant la compilation du moteur.
pub struct Builder {
    set: FilterSet,
    rules: u64,
}

/// Moteur compilé, avec le nombre de règles lues (affiché dans l'app).
pub struct NexaEngine {
    engine: Engine,
    rules: u64,
}

/// Lit une chaîne C ; une chaîne absente ou invalide donne "".
unsafe fn read_str<'a>(s: *const c_char) -> &'a str {
    if s.is_null() {
        return "";
    }
    CStr::from_ptr(s).to_str().unwrap_or("")
}

fn to_c_string(s: String) -> *mut c_char {
    // Une chaîne contenant un zéro interne ne peut pas sortir telle quelle
    CString::new(s.replace('\0', "")).map(CString::into_raw).unwrap_or(ptr::null_mut())
}

/// Lignes de règles d'une liste (sans commentaires ni lignes vides).
fn count_rules(text: &str, hosts: bool) -> u64 {
    text.lines()
        .map(str::trim)
        .filter(|l| {
            !l.is_empty()
                && !l.starts_with('!')
                && !l.starts_with('[')
                && !(hosts && l.starts_with('#'))
        })
        .count() as u64
}

// ------------------------------------------------------------------ listes

#[no_mangle]
pub extern "C" fn nexa_builder_new() -> *mut Builder {
    Box::into_raw(Box::new(Builder { set: FilterSet::new(false), rules: 0 }))
}

/// Ajoute une liste. `hosts` : format « 0.0.0.0 domaine » au lieu d'EasyList.
///
/// # Safety
/// `builder` vient de `nexa_builder_new` ; `text` est une chaîne C valide.
#[no_mangle]
pub unsafe extern "C" fn nexa_builder_add_list(builder: *mut Builder, text: *const c_char, hosts: bool) {
    let Some(builder) = builder.as_mut() else { return };
    let text = read_str(text);
    builder.rules += count_rules(text, hosts);
    let options = ParseOptions {
        format: if hosts { FilterFormat::Hosts } else { FilterFormat::Standard },
        ..ParseOptions::default()
    };
    builder.set.add_filter_list(text.to_owned(), options);
}

/// Compile le moteur. Le `builder` est consommé (ne plus l'utiliser ensuite).
///
/// # Safety
/// `builder` vient de `nexa_builder_new` et n'a pas encore été consommé.
#[no_mangle]
pub unsafe extern "C" fn nexa_builder_build(builder: *mut Builder) -> *mut NexaEngine {
    if builder.is_null() {
        return ptr::null_mut();
    }
    let builder = Box::from_raw(builder);
    let engine = Engine::new_with_filter_set(builder.set);
    Box::into_raw(Box::new(NexaEngine { engine, rules: builder.rules }))
}

// ------------------------------------------------- enregistrement du moteur

/// Moteur compilé sous forme d'octets, pour démarrer sans relire les listes.
/// Le nombre de règles est placé dans les 8 premiers octets.
///
/// # Safety
/// `engine` est un moteur valide ; `out_len` pointe vers un entier modifiable.
#[no_mangle]
pub unsafe extern "C" fn nexa_engine_serialize(engine: *const NexaEngine, out_len: *mut usize) -> *mut u8 {
    let (Some(engine), Some(out_len)) = (engine.as_ref(), out_len.as_mut()) else {
        return ptr::null_mut();
    };
    let mut bytes = engine.rules.to_le_bytes().to_vec();
    bytes.extend_from_slice(&engine.engine.serialize());
    let boxed = bytes.into_boxed_slice();
    *out_len = boxed.len();
    Box::into_raw(boxed) as *mut u8
}

/// Relit un moteur enregistré par `nexa_engine_serialize` ; null si illisible
/// (fichier abîmé, ou écrit par une autre version d'adblock-rust).
///
/// # Safety
/// `data` pointe vers `len` octets lisibles.
#[no_mangle]
pub unsafe extern "C" fn nexa_engine_deserialize(data: *const u8, len: usize) -> *mut NexaEngine {
    if data.is_null() || len < 8 {
        return ptr::null_mut();
    }
    let bytes = slice::from_raw_parts(data, len);
    let rules = u64::from_le_bytes(bytes[..8].try_into().unwrap_or([0; 8]));
    let mut engine = Engine::default();
    match engine.deserialize(&bytes[8..]) {
        Ok(()) => Box::into_raw(Box::new(NexaEngine { engine, rules })),
        Err(_) => ptr::null_mut(),
    }
}

/// # Safety
/// `engine` est un moteur valide ou null.
#[no_mangle]
pub unsafe extern "C" fn nexa_engine_rule_count(engine: *const NexaEngine) -> u64 {
    engine.as_ref().map_or(0, |e| e.rules)
}

/// # Safety
/// `engine` vient de ce module et n'est plus utilisé ensuite.
#[no_mangle]
pub unsafe extern "C" fn nexa_engine_free(engine: *mut NexaEngine) {
    if !engine.is_null() {
        drop(Box::from_raw(engine));
    }
}

// ----------------------------------------------------------------- blocage

/// 1 si la requête doit être bloquée, 0 sinon (y compris adresse illisible).
///
/// `request_type` : document, subdocument, script, stylesheet, image, font,
/// media, xmlhttprequest, other…
///
/// # Safety
/// `engine` est un moteur valide ; les chaînes sont des chaînes C valides.
#[no_mangle]
pub unsafe extern "C" fn nexa_engine_check(
    engine: *const NexaEngine,
    url: *const c_char,
    source_url: *const c_char,
    request_type: *const c_char,
) -> i32 {
    let Some(engine) = engine.as_ref() else { return 0 };
    match Request::new(read_str(url), read_str(source_url), read_str(request_type), "GET") {
        Ok(request) => engine.engine.check_network_request(&request).should_block() as i32,
        Err(_) => 0,
    }
}

// -------------------------------------------------------------- cosmétique

/// Règles cosmétiques propres à la page, en JSON :
/// `{"hide":[sélecteurs…],"exceptions":[…],"generichide":false}`.
///
/// # Safety
/// `engine` est un moteur valide ; `url` est une chaîne C valide.
#[no_mangle]
pub unsafe extern "C" fn nexa_engine_cosmetic(engine: *const NexaEngine, url: *const c_char) -> *mut c_char {
    let Some(engine) = engine.as_ref() else { return ptr::null_mut() };
    let resources = engine.engine.url_cosmetic_resources(read_str(url));
    let mut hide: Vec<&String> = resources.hide_selectors.iter().collect();
    hide.sort();
    let mut exceptions: Vec<&String> = resources.exceptions.iter().collect();
    exceptions.sort();
    let json = serde_json::json!({
        "hide": hide,
        "exceptions": exceptions,
        "generichide": resources.generichide,
    });
    to_c_string(json.to_string())
}

/// Sélecteurs génériques à cacher pour les classes et identifiants trouvés
/// dans la page. Entrées et sortie : tableaux JSON de chaînes.
///
/// # Safety
/// `engine` est un moteur valide ; les chaînes sont des chaînes C valides.
#[no_mangle]
pub unsafe extern "C" fn nexa_engine_hidden_selectors(
    engine: *const NexaEngine,
    classes_json: *const c_char,
    ids_json: *const c_char,
    exceptions_json: *const c_char,
) -> *mut c_char {
    let Some(engine) = engine.as_ref() else { return ptr::null_mut() };
    let parse = |s: *const c_char| -> Vec<String> { serde_json::from_str(read_str(s)).unwrap_or_default() };
    let exceptions: HashSet<String> = parse(exceptions_json).into_iter().collect();
    let selectors = engine
        .engine
        .hidden_class_id_selectors(parse(classes_json), parse(ids_json), &exceptions);
    to_c_string(serde_json::Value::from(selectors).to_string())
}

// ---------------------------------------------------------------- mémoire

/// # Safety
/// `s` vient de ce module (ou est null) et n'est plus utilisée ensuite.
#[no_mangle]
pub unsafe extern "C" fn nexa_string_free(s: *mut c_char) {
    if !s.is_null() {
        drop(CString::from_raw(s));
    }
}

/// # Safety
/// `data` et `len` viennent de `nexa_engine_serialize` ; plus utilisés ensuite.
#[no_mangle]
pub unsafe extern "C" fn nexa_bytes_free(data: *mut u8, len: usize) {
    if !data.is_null() {
        drop(Box::from_raw(ptr::slice_from_raw_parts_mut(data, len)));
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn c(s: &str) -> CString {
        CString::new(s).unwrap()
    }

    unsafe fn engine_with(list: &str, hosts: bool) -> *mut NexaEngine {
        let b = nexa_builder_new();
        nexa_builder_add_list(b, c(list).as_ptr(), hosts);
        nexa_builder_build(b)
    }

    unsafe fn check(e: *const NexaEngine, url: &str, source: &str, kind: &str) -> i32 {
        nexa_engine_check(e, c(url).as_ptr(), c(source).as_ptr(), c(kind).as_ptr())
    }

    #[test]
    fn bloque_selon_les_regles_et_les_exceptions() {
        unsafe {
            let e = engine_with("||ads.example.com^\n||cdn.example.com/ads/*\n@@||ads.example.com/ok.js", false);
            assert_eq!(check(e, "https://ads.example.com/x.js", "https://site.ml/", "script"), 1);
            assert_eq!(check(e, "https://ads.example.com/ok.js", "https://site.ml/", "script"), 0);
            assert_eq!(check(e, "https://cdn.example.com/ads/a.png", "https://site.ml/", "image"), 1);
            assert_eq!(check(e, "https://cdn.example.com/img/a.png", "https://site.ml/", "image"), 0);
            assert_eq!(check(e, "pas une adresse", "", "other"), 0);
            assert_eq!(nexa_engine_rule_count(e), 3);
            nexa_engine_free(e);
        }
    }

    #[test]
    fn format_hosts() {
        unsafe {
            let e = engine_with("# commentaire\n0.0.0.0 tracker.ml\n", true);
            assert_eq!(check(e, "https://a.tracker.ml/p", "https://site.ml/", "image"), 1);
            assert_eq!(nexa_engine_rule_count(e), 1);
            nexa_engine_free(e);
        }
    }

    #[test]
    fn enregistrement_puis_relecture() {
        unsafe {
            let e = engine_with("||ads.example.com^\nsite.ml##.pub", false);
            let mut len = 0usize;
            let bytes = nexa_engine_serialize(e, &mut len);
            let copy = nexa_engine_deserialize(bytes, len);
            assert!(!copy.is_null());
            assert_eq!(check(copy, "https://ads.example.com/x", "https://site.ml/", "script"), 1);
            assert_eq!(nexa_engine_rule_count(copy), 2);
            nexa_bytes_free(bytes, len);
            assert!(nexa_engine_deserialize([1u8, 2, 3].as_ptr(), 3).is_null());
            nexa_engine_free(e);
            nexa_engine_free(copy);
        }
    }

    #[test]
    fn regles_cosmetiques() {
        unsafe {
            let e = engine_with("site.ml##.pub-haut\n##.ad-banner\n###pub\n##div > .sponsor", false);
            let raw = nexa_engine_cosmetic(e, c("https://www.site.ml/page").as_ptr());
            let json = CStr::from_ptr(raw).to_str().unwrap().to_owned();
            nexa_string_free(raw);
            assert!(json.contains(".pub-haut"), "{json}");
            // Sélecteur générique complexe : appliqué sur toutes les pages
            assert!(json.contains("div > .sponsor"), "{json}");

            let raw = nexa_engine_hidden_selectors(
                e,
                c(r#"["ad-banner","texte"]"#).as_ptr(),
                c(r#"["pub"]"#).as_ptr(),
                c("[]").as_ptr(),
            );
            let selectors: Vec<String> = serde_json::from_str(CStr::from_ptr(raw).to_str().unwrap()).unwrap();
            nexa_string_free(raw);
            assert!(selectors.iter().any(|s| s == ".ad-banner"), "{selectors:?}");
            assert!(selectors.iter().any(|s| s == "#pub"), "{selectors:?}");
            nexa_engine_free(e);
        }
    }
}
