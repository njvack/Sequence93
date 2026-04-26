// Sequence93 — Toolbar component (macOS 26 Liquid Glass)

function Toolbar({ track, isPlaying, onPlay, onPause, onStop, elapsed, onToggleInspector, inspectorVisible }) {
  const fmtTime = (s) => {
    const m = Math.floor(s/60), sec = Math.floor(s%60);
    return `${String(m).padStart(2,"0")}:${String(sec).padStart(2,"0")}`;
  };

  const S = {
    root: {
      display: "flex", alignItems: "center", gap: 8,
      background: "rgba(20,18,22,0.80)",
      backdropFilter: "blur(40px) saturate(160%)",
      WebkitBackdropFilter: "blur(40px) saturate(160%)",
      borderBottom: "0.5px solid rgba(255,255,255,0.08)",
      padding: "0 14px", height: 42, flexShrink: 0, userSelect: "none",
    },
    btn: {
      display: "flex", alignItems: "center", justifyContent: "center",
      width: 30, height: 30, borderRadius: 8,
      border: "0.5px solid rgba(255,255,255,0.13)",
      background: "rgba(255,255,255,0.07)",
      backdropFilter: "blur(10px)",
      cursor: "pointer", color: "#e6e2e6",
      transition: "background 0.1s",
    },
    btnActive: {
      background: "rgba(85,165,246,0.18)",
      border: "0.5px solid rgba(85,165,246,0.30)",
    },
    btnDisabled: { opacity: 0.28, cursor: "not-allowed" },
    divider: { width: "0.5px", height: 20, background: "rgba(255,255,255,0.12)", margin: "0 2px" },
    song: { flex: 1, textAlign: "center", fontSize: 13, fontWeight: 600, color: "#e6e2e6", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", letterSpacing: "-0.01em" },
    noSong: { flex: 1, textAlign: "center", fontSize: 13, color: "#5b565e" },
    meta: { display: "flex", gap: 10, alignItems: "center" },
    metaItem: { display: "flex", flexDirection: "column", alignItems: "flex-end" },
    metaVal: { fontSize: 12, fontWeight: 500, color: "#e6e2e6", lineHeight: 1.2 },
    metaLabel: { fontSize: 8, color: "#666166", letterSpacing: "0.06em", textTransform: "uppercase", marginTop: 1 },
    tag: {
      fontSize: 10, fontWeight: 600, color: "#55a5f6",
      background: "rgba(85,165,246,0.14)", padding: "2px 7px", borderRadius: 6,
      border: "0.5px solid rgba(85,165,246,0.25)",
    },
    openBtn: {
      display: "flex", alignItems: "center", gap: 5,
      padding: "4px 10px", borderRadius: 8,
      border: "0.5px solid rgba(255,255,255,0.13)",
      background: "rgba(255,255,255,0.06)",
      cursor: "pointer", fontSize: 12, color: "#989498",
      fontFamily: "-apple-system, sans-serif",
    },
    inspBtn: (on) => ({
      display: "flex", alignItems: "center", justifyContent: "center",
      width: 28, height: 28, borderRadius: 7,
      border: on ? "0.5px solid rgba(85,165,246,0.30)" : "0.5px solid rgba(255,255,255,0.10)",
      background: on ? "rgba(85,165,246,0.15)" : "rgba(255,255,255,0.05)",
      cursor: "pointer",
    }),
  };

  return (
    <div style={S.root}>
      <button style={S.openBtn} title="Open file (⌘O)">
        <svg width="12" height="12" viewBox="0 0 16 16" fill="#989498"><path d="M1 3a1 1 0 011-1h4l2 2h6a1 1 0 011 1v8a1 1 0 01-1 1H2a1 1 0 01-1-1V3z"/></svg>
        Open
      </button>
      <div style={S.divider}/>
      <button style={{...S.btn, ...(isPlaying ? S.btnDisabled : {})}} onClick={!isPlaying ? onPlay : undefined}>
        <svg width="10" height="10" viewBox="0 0 16 16" fill="#e6e2e6"><path d="M3 2l11 6-11 6V2z"/></svg>
      </button>
      <button style={{...S.btn, ...(isPlaying ? S.btnActive : S.btnDisabled)}} onClick={isPlaying ? onPause : undefined}>
        <svg width="10" height="10" viewBox="0 0 16 16" fill="#e6e2e6"><rect x="3" y="2" width="4" height="12"/><rect x="9" y="2" width="4" height="12"/></svg>
      </button>
      <button style={{...S.btn, ...(!track ? S.btnDisabled : {})}} onClick={track ? onStop : undefined}>
        <svg width="10" height="10" viewBox="0 0 16 16" fill="#e6e2e6"><rect x="2" y="2" width="12" height="12"/></svg>
      </button>
      <div style={S.divider}/>
      {track ? <div style={S.song}>{track.title}</div> : <div style={S.noSong}>No file loaded</div>}
      <div style={S.divider}/>
      {track && (
        <div style={S.meta}>
          <div style={S.metaItem}><div style={S.metaVal}>{isPlaying ? fmtTime(elapsed) : "—"}</div><div style={S.metaLabel}>Time</div></div>
          <div style={S.metaItem}><div style={S.metaVal}>125</div><div style={S.metaLabel}>BPM</div></div>
          <div style={S.metaItem}><div style={S.metaVal}>{track.duration}</div><div style={S.metaLabel}>Length</div></div>
          <span style={S.tag}>{track.format}</span>
        </div>
      )}
      <div style={S.divider}/>
      <button style={S.inspBtn(inspectorVisible)} onClick={onToggleInspector} title="Toggle Inspector">
        <svg width="13" height="13" viewBox="0 0 16 16" fill="none">
          <rect x="10" y="2" width="4" height="12" rx="1.5" fill={inspectorVisible ? "#55a5f6" : "#666166"}/>
          <rect x="2" y="2" width="7" height="12" rx="1.5" fill={inspectorVisible ? "#55a5f6" : "#666166"}/>
        </svg>
      </button>
    </div>
  );
}

Object.assign(window, { Toolbar });
