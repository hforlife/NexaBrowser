//! Mesure : temps de compilation des listes, taille du moteur enregistré,
//! temps de relecture et de vérification. `cargo run --release --example mesure -- liste1.txt liste2.txt`
use std::time::Instant;

use adblock::lists::{FilterSet, ParseOptions};
use adblock::request::Request;
use adblock::Engine;

fn main() {
    let start = Instant::now();
    let mut set = FilterSet::new(false);
    for path in std::env::args().skip(1) {
        set.add_filter_list(std::fs::read_to_string(&path).unwrap(), ParseOptions::default());
    }
    let engine = Engine::new_with_filter_set(set);
    println!("compilation : {:?}", start.elapsed());

    let bytes = engine.serialize();
    println!("moteur enregistré : {} Ko", bytes.len() / 1024);
    let start = Instant::now();
    let mut copy = Engine::default();
    copy.deserialize(&bytes).unwrap();
    println!("relecture : {:?}", start.elapsed());

    let urls = [
        "https://securepubads.g.doubleclick.net/tag/js/gpt.js",
        "https://www.google-analytics.com/analytics.js",
        "https://fr.wikipedia.org/static/images/logo.png",
        "https://cdn.lemonde.fr/assets/app.js",
        "https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js",
    ];
    let start = Instant::now();
    let mut blocked = 0;
    for _ in 0..2000 {
        for u in urls {
            let r = Request::new(u, "https://www.lemonde.fr/", "script", "GET").unwrap();
            if copy.check_network_request(&r).should_block() {
                blocked += 1;
            }
        }
    }
    println!("vérification : {:?} par requête ({} bloquées sur 10000)", start.elapsed() / 10000, blocked);
}
