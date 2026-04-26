// Sequence93 — Sidebar (Playlist) — macOS 26 Liquid Glass

function Sidebar({ tracks, currentId, onSelect }) {
  const S = {
    root: {
      width: 210, flexShrink: 0,
      // Floating glass panel
      margin: "8px 0 8px 8px",
      borderRadius: 14,
      background: "rgba(22,20,24,0.72)",
      backdropFilter: "blur(48px) saturate(160%)",
      WebkitBackdropFilter: "blur(48px) saturate(160%)",
      border: "0.5px solid rgba(255,255,255,0.09)",
      boxShadow: "0 4px 24px rgba(0,0,0,0.30), inset 0 1px 0 rgba(255,255,255,0.06)",
      display: "flex", flexDirection: "column", overflow: "hidden",
    },
    header: {
      padding: "10px 12px 5px",
      fontSize: 9, fontWeight: 600, letterSpacing: "0.08em",
      textTransform: "uppercase", color: "#5b565e",
      borderBottom: "0.5px solid rgba(255,255,255,0.06)", userSelect: "none",
    },
    list: { flex: 1, overflowY: "auto", padding: "4px 0" },
    item: (selected, playing) => ({
      display: "flex", alignItems: "center", gap: 6,
      padding: "5px 10px 5px 8px", cursor: "pointer",
      background: selected ? "rgba(85,165,246,0.12)" : "transparent",
      borderLeft: playing ? "2px solid #55a5f6" : "2px solid transparent",
      transition: "background 0.1s",
    }),
    playDot: { width: 6, height: 6, borderRadius: "50%", background: "#55a5f6", flexShrink: 0 },
    playedDot: { width: 4, height: 4, borderRadius: "50%", background: "#5b565e", flexShrink: 0, margin: "0 1px" },
    spacer: { width: 6, flexShrink: 0 },
    info: { flex: 1, minWidth: 0 },
    title: (playing) => ({ fontSize: 12, color: playing ? "#55a5f6" : "#e6e2e6", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis", lineHeight: 1.35 }),
    composer: { fontSize: 10, color: "#5b565e", lineHeight: 1.3 },
    dur: { fontSize: 10, color: "#5b565e", fontFamily: '"SF Mono","Menlo",monospace', flexShrink: 0 },
    footer: {
      borderTop: "0.5px solid rgba(255,255,255,0.06)", padding: "7px 10px",
    },
    addBtn: {
      display: "flex", alignItems: "center", gap: 5,
      background: "none", border: "none", cursor: "pointer",
      color: "#666166", fontSize: 11, fontFamily: "-apple-system, sans-serif", padding: 0,
    },
  };

  return (
    <div style={S.root}>
      <div style={S.header}>Queue</div>
      <div style={S.list}>
        {tracks.map(t => {
          const selected = t.id === currentId;
          return (
            <div key={t.id} style={S.item(selected, selected)} onClick={() => onSelect(t.id)}>
              {selected ? <div style={S.playDot}/> : t.played ? <div style={S.playedDot}/> : <div style={S.spacer}/>}
              <div style={S.info}>
                <div style={S.title(selected)}>{t.title}</div>
                <div style={S.composer}>{t.composer}</div>
              </div>
              <div style={S.dur}>{t.duration}</div>
            </div>
          );
        })}
      </div>
      <div style={S.footer}>
        <button style={S.addBtn}>
          <svg width="11" height="11" viewBox="0 0 16 16"><path d="M8 2v12M2 8h12" stroke="#666166" strokeWidth="2" strokeLinecap="round"/></svg>
          Add files…
        </button>
      </div>
    </div>
  );
}

Object.assign(window, { Sidebar });
