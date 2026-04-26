// Sequence93 — PatternView + ChannelHeaders

const { useRef, useEffect, useState } = React;

function ChannelScope({ isPlaying, index }) {
  const canvasRef = useRef(null);
  const animRef = useRef(null);
  const phaseRef = useRef(Math.random() * Math.PI * 2);
  const freqs = [2.1, 3.3, 5.7, 1.8];

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    let t = 0;
    function draw() {
      const w = canvas.offsetWidth, h = canvas.offsetHeight;
      if (!w || !h) { animRef.current = requestAnimationFrame(draw); return; }
      canvas.width = w; canvas.height = h;
      const ctx = canvas.getContext('2d');
      ctx.fillStyle = '#111012'; ctx.fillRect(0, 0, w, h);
      if (!isPlaying) {
        ctx.beginPath(); ctx.strokeStyle = '#415e5560'; ctx.lineWidth = 1;
        ctx.moveTo(0, h/2); ctx.lineTo(w, h/2); ctx.stroke();
        return;
      }
      ctx.beginPath(); ctx.strokeStyle = '#6a988a'; ctx.lineWidth = 1.5;
      const freq = freqs[index % freqs.length];
      for (let x = 0; x < w; x++) {
        const phase = (x / w) * Math.PI * 2 * freq + t + phaseRef.current;
        const amp = 0.5 + 0.3 * Math.sin(t * 0.3 + index);
        const y = h/2 + Math.sin(phase) * (h/2 - 3) * amp;
        x === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y);
      }
      ctx.stroke();
      t += 0.08;
      animRef.current = requestAnimationFrame(draw);
    }
    draw();
    return () => cancelAnimationFrame(animRef.current);
  }, [isPlaying]);

  return <canvas ref={canvasRef} style={{width:"100%", height:"100%", display:"block"}}/>;
}

const CH_LABELS = ["CH 1","CH 2","CH 3","CH 4"];
const CH_EFFECTS = ["slide ↑","vibrato","arpeggio","—"];
const CH_SAMPLES = ["bass_loop","lead_synth","hihat_open","pad_strings"];

function ChannelHeaders({ isPlaying }) {
  return (
    <div style={{display:"flex", gap:1, background:"#2a282a", borderBottom:"1px solid #2a282a", flexShrink:0}}>
      {[0,1,2,3].map(i => (
        <div key={i} style={{flex:1, background:"#1f1e1f", padding:"6px 6px 5px", display:"flex", flexDirection:"column", gap:3}}>
          <div style={{fontSize:9, fontWeight:600, letterSpacing:"0.06em", textTransform:"uppercase", color:"#5b565e", textAlign:"center"}}>
            {CH_LABELS[i]}
          </div>
          <div style={{height:38, background:"#111012", borderRadius:2, overflow:"hidden"}}>
            <ChannelScope isPlaying={isPlaying} index={i}/>
          </div>
          <div style={{fontSize:9, color:"#989498", textAlign:"center", fontFamily:'"SF Mono","Menlo",monospace', overflow:"hidden", textOverflow:"ellipsis", whiteSpace:"nowrap"}}>
            {isPlaying ? CH_SAMPLES[i] : "—"}
          </div>
          <div style={{fontSize:9, color: isPlaying ? "#dcf41f" : "#5b565e", textAlign:"center", fontFamily:'"SF Mono","Menlo",monospace'}}>
            {isPlaying ? CH_EFFECTS[i] : "—"}
          </div>
        </div>
      ))}
    </div>
  );
}

function PatternRow({ cells, isPlayhead, isDim, rowNum }) {
  const noteColor  = (n) => n === "---" ? "#666166" : "#55a5f6";
  const sampColor  = (s) => s === "--"  ? "#666166" : "#f9ca54";
  const effectColor= (e) => e === "---" ? "#666166" : "#dcf41f";
  const dimStyle = isDim ? {opacity: 0.4} : {};

  return (
    <div style={{
      display:"flex", alignItems:"center",
      background: isPlayhead ? "#1e3b5530" : "transparent",
      borderLeft: isPlayhead ? "2px solid #55a5f6" : "2px solid transparent",
      ...dimStyle,
    }}>
      <div style={{width:26, fontSize:9, color:"#5b565e", textAlign:"right", padding:"1px 4px", fontFamily:'"SF Mono","Menlo",monospace', flexShrink:0}}>
        {String(rowNum).padStart(2,"0")}
      </div>
      {cells.map((cell, ci) => (
        <div key={ci} style={{flex:1, textAlign:"center", fontSize:11, fontWeight:500, fontFamily:'"SF Mono","Menlo",monospace', padding:"2px 0"}}>
          <span style={{color: noteColor(cell[0])}}>{cell[0]}</span>{" "}
          <span style={{color: sampColor(cell[1])}}>{cell[1]}</span>{" "}
          <span style={{color: effectColor(cell[2])}}>{cell[2]}</span>
        </div>
      ))}
    </div>
  );
}

function OrderDivider({ order, pattern }) {
  return (
    <div style={{fontSize:9, color:"#5b565e", padding:"3px 6px", borderTop:"1px solid #2a282a", borderBottom:"1px solid #2a282a", background:"#181618", letterSpacing:"0.04em"}}>
      Order {order} · Pattern {pattern}
    </div>
  );
}

function PatternView({ isPlaying, rowIndex }) {
  const scrollRef = useRef(null);
  const ROW_H = 18;

  useEffect(() => {
    if (!scrollRef.current) return;
    const target = Math.max(0, rowIndex * ROW_H - 60);
    scrollRef.current.scrollTop = target;
  }, [rowIndex]);

  if (!isPlaying) {
    return (
      <div style={{flex:1, background:"#111012", display:"flex", alignItems:"center", justifyContent:"center"}}>
        <div style={{textAlign:"center", color:"#5b565e"}}>
          <div style={{fontSize:13, marginBottom:4}}>No file loaded</div>
          <div style={{fontSize:11}}>Drag a .mod file here or use Open</div>
        </div>
      </div>
    );
  }

  return (
    <div ref={scrollRef} style={{flex:1, background:"#111012", overflowY:"auto", scrollBehavior:"smooth"}}>
      <OrderDivider order={0} pattern={0}/>
      {PATTERN_DATA.map((cells, i) => (
        <PatternRow key={i} cells={cells} isPlayhead={i === rowIndex} isDim={i > rowIndex + 4} rowNum={i}/>
      ))}
      <OrderDivider order={1} pattern={3}/>
      {PATTERN_DATA.slice(0,16).map((cells, i) => (
        <PatternRow key={`b${i}`} cells={cells} isPlayhead={false} isDim={true} rowNum={i}/>
      ))}
    </div>
  );
}

Object.assign(window, { ChannelHeaders, PatternView });
