//! Wer darf den Server erreichen, und wer ist der Absender einer Anfrage?
//!
//! - `CULINARIUM_TRUSTED_PROXIES`: Adressen der eigenen Reverse-Proxys (z. B. der Synology),
//!   als Liste wie „172.16.0.0/12, 127.0.0.1“ oder einfach „private“. Nur bei Anfragen von
//!   dort gilt die Absenderangabe `X-Forwarded-For`; von allen anderen wird sie übergangen.
//! - `CULINARIUM_NETWORK=lan`: nur Absender aus privaten Netzen (Heimnetz, VPN) werden bedient.

use axum::extract::{ConnectInfo, Request, State};
use axum::http::StatusCode;
use axum::http::request::Parts;
use axum::middleware::Next;
use axum::response::{IntoResponse, Response};
use std::net::{IpAddr, SocketAddr};

use crate::error::ApiError;
use crate::state::AppState;

/// Ein Adressbereich wie 192.168.0.0/16
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Net {
    addr: IpAddr,
    prefix: u8,
}

impl Net {
    fn bits(ip: IpAddr) -> (u128, u8) {
        match ip {
            IpAddr::V4(v4) => (u128::from(u32::from(v4)), 32),
            IpAddr::V6(v6) => (u128::from(v6), 128),
        }
    }

    pub fn contains(&self, ip: IpAddr) -> bool {
        let ip = match ip {
            IpAddr::V6(v6) => v6.to_ipv4_mapped().map_or(ip, IpAddr::V4),
            v4 => v4,
        };
        let ((net, width), (addr, other)) = (Self::bits(self.addr), Self::bits(ip));
        if width != other {
            return false;
        }
        let shift = u32::from(width - self.prefix);
        let mask = if shift >= 128 { 0 } else { u128::MAX << shift };
        // Nur die Breite der Adressart zählt
        let full = if width == 32 {
            u128::from(u32::MAX)
        } else {
            u128::MAX
        };
        (net & mask & full) == (addr & mask & full)
    }

    pub fn parse(s: &str) -> Option<Self> {
        let (addr, prefix) = match s.split_once('/') {
            Some((a, p)) => (a.trim().parse().ok()?, Some(p.trim().parse().ok()?)),
            None => (s.trim().parse().ok()?, None),
        };
        let width = if matches!(addr, IpAddr::V4(_)) {
            32
        } else {
            128
        };
        let prefix = prefix.unwrap_or(width);
        (prefix <= width).then_some(Self { addr, prefix })
    }
}

/// Private Netze: Heimnetz, Docker, VPN-Bereiche, eigener Rechner
pub fn private_nets() -> Vec<Net> {
    [
        "10.0.0.0/8",
        "172.16.0.0/12",
        "192.168.0.0/16",
        "100.64.0.0/10",
        "127.0.0.0/8",
        "169.254.0.0/16",
        "fc00::/7",
        "fe80::/10",
        "::1/128",
    ]
    .into_iter()
    .filter_map(Net::parse)
    .collect()
}

/// Endungen, die es nur im eigenen Netz gibt (gleiche Liste wie bei GoodsList und Cartarium)
const LOCAL_SUFFIXES: [&str; 4] = [".local", ".lan", ".home.arpa", ".internal"];

/// https immer, http nur zu Adressen im lokalen Netz. Dieselbe Regel steht in der App
/// (`core/server_url.dart`) und in den anderen Projekten (`testdata/server-addresses.json`).
/// Fragt nie das DNS.
pub fn http_allowed(value: &str) -> bool {
    let Ok(url) = url::Url::parse(value) else {
        return false;
    };
    match (url.scheme(), url.host()) {
        ("https", Some(_)) => true,
        // Nur in der üblichen Schreibweise: 2130706433 oder 0x7f.1 wären dieselbe Adresse in Verkleidung
        ("http", Some(url::Host::Ipv4(ip))) => {
            is_private(ip.into()) && typed_host(value) == ip.to_string()
        }
        ("http", Some(url::Host::Ipv6(ip))) => {
            ip.to_ipv4_mapped().is_none() && is_private(ip.into())
        }
        ("http", Some(url::Host::Domain(name))) => {
            let name = name.trim_end_matches('.');
            match name.contains('.') {
                true => LOCAL_SUFFIXES.iter().any(|s| name.ends_with(s)),
                false => name.starts_with(|c: char| c.is_ascii_alphabetic()),
            }
        }
        _ => false,
    }
}

/// Der Rechnername, wie er in der Adresse steht (ohne Benutzer, Port und Pfad)
fn typed_host(url: &str) -> &str {
    let rest = url.split_once("://").map_or(url, |(_, rest)| rest);
    let authority = rest.split(['/', '?', '#']).next().unwrap_or_default();
    let host = authority
        .rsplit_once('@')
        .map_or(authority, |(_, host)| host);
    host.split(':').next().unwrap_or_default()
}

fn is_private(ip: IpAddr) -> bool {
    private_nets().iter().any(|n| n.contains(ip))
}

/// Liste aus der Umgebungsvariable; „private“ steht für alle privaten Netze
pub fn parse_list(s: &str) -> Result<Vec<Net>, String> {
    let mut out = Vec::new();
    for part in s.split(',').map(str::trim).filter(|p| !p.is_empty()) {
        if part.eq_ignore_ascii_case("private") {
            out.extend(private_nets());
        } else {
            out.push(Net::parse(part).ok_or_else(|| format!("„{part}“ ist keine Adresse"))?);
        }
    }
    Ok(out)
}

#[derive(Default)]
pub struct NetGuard {
    pub trusted_proxies: Vec<Net>,
    /// Nur private Netze bedienen
    pub lan_only: bool,
}

impl NetGuard {
    /// Absender: die Adresse der Verbindung; kommt sie von einem eigenen Proxy, die letzte
    /// Adresse in `X-Forwarded-For`, die nicht selbst einer der eigenen Proxys ist.
    pub fn client(&self, parts: &Parts) -> Option<IpAddr> {
        let peer = parts
            .extensions
            .get::<ConnectInfo<SocketAddr>>()
            .map(|c| c.0.ip())?;
        if !self.trusted_proxies.iter().any(|n| n.contains(peer)) {
            return Some(peer);
        }
        let forwarded: Vec<IpAddr> = parts
            .headers
            .get_all("x-forwarded-for")
            .iter()
            .filter_map(|v| v.to_str().ok())
            .flat_map(|v| v.split(','))
            .map(|a| a.trim().parse())
            .collect::<Result<_, _>>()
            .ok()?;
        Some(
            forwarded
                .into_iter()
                .rev()
                .find(|ip| !self.trusted_proxies.iter().any(|n| n.contains(*ip)))
                .unwrap_or(peer),
        )
    }

    /// Schlüssel für die Fehlversuch-Bremse: die Adresse, bei IPv6 der ganze /64-Anschluss
    /// (ein Anschluss hat meist so viele Adressen, dass einzelne gar nichts bremsen würden)
    pub fn limit_key(ip: Option<IpAddr>) -> String {
        match ip {
            Some(IpAddr::V6(v6)) if v6.to_ipv4_mapped().is_none() => {
                let s = v6.segments();
                format!("{:x}:{:x}:{:x}:{:x}::/64", s[0], s[1], s[2], s[3])
            }
            Some(IpAddr::V6(v6)) => v6
                .to_ipv4_mapped()
                .map(|v4| v4.to_string())
                .unwrap_or_default(),
            Some(ip) => ip.to_string(),
            None => "?".to_owned(),
        }
    }
}

/// Lehnt im Modus „nur Heimnetz“ alle Absender außerhalb privater Netze ab.
pub async fn middleware(State(state): State<AppState>, req: Request, next: Next) -> Response {
    if !state.guard.lan_only {
        return next.run(req).await;
    }
    let (parts, body) = req.into_parts();
    let allowed = state.guard.client(&parts).is_some_and(is_private);
    if !allowed {
        return ApiError::new(StatusCode::FORBIDDEN, "network_not_allowed").into_response();
    }
    next.run(Request::from_parts(parts, body)).await
}

#[cfg(test)]
mod tests {
    use super::*;
    use axum::http::Request;

    #[test]
    fn http_nur_im_lokalen_netz() {
        for h in [
            "192.168.178.30:8080",
            "10.0.0.5",
            "100.64.0.1",
            "127.0.0.1:1",
            "diskstation",
            "nas.lan",
            "nas.local:8080",
            "[fd00::1]:8080",
        ] {
            assert!(http_allowed(&format!("http://{h}")), "{h}");
        }
        for h in [
            "liste.example.de",
            "8.8.8.8",
            "134744072",
            "172.32.0.1",
            "[2001:db8::1]",
            "nas.fritz.box",
            "192.168.1.1.example.de",
        ] {
            assert!(!http_allowed(&format!("http://{h}")), "{h}");
            assert!(http_allowed(&format!("https://{h}")), "{h}");
        }
    }

    /// Dieselbe Datei liegt in allen Projekten; der Server prüft die Adressen mit Schema
    #[test]
    fn gemeinsame_testadressen() {
        let list: serde_json::Value =
            serde_json::from_str(include_str!("../../testdata/server-addresses.json")).unwrap();
        for case in list["urls"].as_array().unwrap() {
            let url = case["url"].as_str().unwrap();
            assert_eq!(
                http_allowed(url),
                case["allowed"].as_bool().unwrap(),
                "{url}"
            );
        }
    }

    fn parts(peer: &str, forwarded: &[&str]) -> Parts {
        let mut b = Request::builder();
        for f in forwarded {
            b = b.header("x-forwarded-for", *f);
        }
        let (mut p, _) = b.body(()).unwrap().into_parts();
        p.extensions.insert(ConnectInfo::<SocketAddr>(
            format!("{peer}:1234").parse().unwrap(),
        ));
        p
    }

    #[test]
    fn networks() {
        let net = Net::parse("172.16.0.0/12").unwrap();
        assert!(net.contains("172.17.0.1".parse().unwrap()));
        assert!(!net.contains("172.32.0.1".parse().unwrap()));
        assert!(net.contains("::ffff:172.17.0.1".parse().unwrap()));
        assert!(Net::parse("::1").unwrap().contains("::1".parse().unwrap()));
        assert!(parse_list("private, 203.0.113.0/24").unwrap().len() > 9);
        assert!(parse_list("kaputt").is_err());
        assert!(Net::parse("10.0.0.0/33").is_none());
    }

    #[test]
    fn client_address() {
        let g = NetGuard {
            trusted_proxies: parse_list("172.16.0.0/12").unwrap(),
            lan_only: false,
        };
        // Von einem eigenen Proxy: der weitergeleitete Absender
        assert_eq!(
            g.client(&parts("172.17.0.1", &["1.2.3.4, 203.0.113.9"])),
            Some("203.0.113.9".parse().unwrap())
        );
        // Direkt, nicht über den Proxy: die Angabe ist nur eine Behauptung
        assert_eq!(
            g.client(&parts("203.0.113.5", &["192.168.1.2"])),
            Some("203.0.113.5".parse().unwrap())
        );
        // Unlesbare Angabe vom Proxy: kein Absender (zählt dann als „?“)
        assert_eq!(g.client(&parts("172.17.0.1", &["kein-ip"])), None);
        assert_eq!(
            NetGuard::limit_key(Some("2001:db8:1:2:aaaa::1".parse().unwrap())),
            "2001:db8:1:2::/64"
        );
    }
}
