// Sequence93 — Inspector (Sample List) — macOS 26 Liquid Glass

function Inspector({ samples, isVisible }) {
  const S = {
    root: {
      width: isVisible ? 200 : 0,
      flexShrink: 0, overflow: "hidden",
      transition: "width 0.2s ease",
      // Floating glass panel
      margin: "8px 8px 8px 0",
      borderRadius: isVisible ? 14 : 0,
      background: "rgba(22,20,24,0.72)",
      backdropFilter: "blur(48px) saturate(160%)",
      WebkitBackdropFilter: "blur(48px) saturate(160%)",
      border: isVisible ? "0.5px solid rgba(255,255,255,0.09)" : "none",
      boxShadow: isVisible ? "0 4px 24px rgba(0,0,0,0.30), inset 0 1px 0 rgba(255,255,255,0.06)" : "none",
      display: "flex", flexDirection: "column",
    },
    header: {
      padding: "10px 12px 5px",
      fontSize: 9, fontWeight: 600, letterSpacing: "0.08em",
      textTransform: "uppercase", color: "#5b565e",
      borderBottom: "0.5px solid rgba(255,255,255,0.06)", userSelect: "none",
      flexShrink: 0,
    },
    list: { flex: 1, overflowY: "auto", padding: "4px 0" },
    item: (active) => ({
      display: "flex", alignItems: "center", gap: 6,
      padding: "3px 10px",
      background: active ? "rgba(85,165,246,0.10)" : "transparent",
    }),
    num: { width: 18, fontSize: 10, fontFamily: '"SF Mono","Menlo",monospace', color: "#5b565e", textAlign: "right", flexShrink: 0 },
    bar: { width: 48, height: 2, background: "rgba(255,255,255,0.08)", borderRadius: 1, flexShrink: 0 },
    barFill: (vol, active) => ({ height: "100%", borderRadius: 1, background: active ? "#55a5f6" : "#5b565e", width: `${Math.round(vol*100)}%` }),
    name: (active) => ({ fontSize: 10, fontFamily: '"SF Mono","Menlo",monospace', color: active ? "#e6e2e6" : "#5b565e", flex: 1, whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }),
  };

  return (
    <div style={S.root}>
      {isVisible && <>
        <div style={S.header}>Samples</div>
        <div style={S.list}>
          {samples.map(s => (
            <div key={s.num} style={S.item(s.active)}>
              <div style={S.num}>{s.num}</div>
              <div style={S.bar}><div style={S.barFill(s.vol, s.active)}/></div>
              <div style={S.name(s.active)}>{s.name}</div>
            </div>
          ))}
        </div>
      </>}
    </div>
  );
}

Object.assign(window, { Inspector });
