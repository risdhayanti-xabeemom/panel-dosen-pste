"""Panel Dosen: rekap kelas/CPMK (rubrik 0-4), DPA, dan bimbingan proyek akhir.

Aplikasi front-end mandiri (panel_dosen/index.html) disematkan ke Streamlit.
Jika secrets Supabase tersedia, data tiap dosen disinkronkan ke Supabase
(login email + kata sandi, dilindungi RLS). Tanpa secrets, data tersimpan di
peramban masing-masing dosen dan dapat dicadangkan sebagai berkas JSON.
"""
from __future__ import annotations

import json
from pathlib import Path

import streamlit as st
import streamlit.components.v1 as components

HTML_PATH = Path(__file__).parent / "panel_dosen" / "index.html"
MARKER = "/*__PDTE_CFG__*/{}"


def supabase_config() -> dict[str, str]:
    try:
        section = st.secrets["supabase"]
        url = str(section["url"]).rstrip("/")
        key = str(section["anon_key"])
    except Exception:
        return {}
    return {"url": url, "key": key} if url and key else {}


def render_panel_dosen() -> None:
    html = HTML_PATH.read_text(encoding="utf-8")
    config = supabase_config()
    if config:
        # Hanya anon key (publik, dibatasi RLS) yang pernah masuk ke halaman.
        token = st.query_params.get("m", "")
        if token:
            config["m"] = str(token)  # tautan pribadi mahasiswa
        try:
            config["base"] = str(st.context.url).split("?")[0]
        except Exception:
            pass
        html = html.replace(MARKER, json.dumps(config).replace("<", "\\u003c"), 1)
    else:
        st.warning(
            "Login dosen dan tautan mahasiswa belum aktif karena Supabase belum dihubungkan "
            "(isi Secrets `[supabase]`, lihat README). Saat ini data hanya tersimpan di peramban ini."
        )
    components.html(html, height=1500, scrolling=True)


def main() -> None:
    st.set_page_config(page_title="Panel Dosen PSTE", layout="wide", initial_sidebar_state="collapsed")
    st.markdown(
        "<style>header[data-testid='stHeader']{display:none}.block-container{padding-top:.5rem;padding-bottom:0}</style>",
        unsafe_allow_html=True,
    )
    render_panel_dosen()


main()
