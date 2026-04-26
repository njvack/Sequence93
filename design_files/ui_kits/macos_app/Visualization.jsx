// Sequence93 — Bottom visualization strip (stereo oscilloscope)

const { useRef: useRefViz, useEffect: useEffectViz } = React;

function VisualizationStrip({ isPlaying }) {
  const canvasRef = useRefViz(null);
  const animRef = useRefViz(null);

  useEffectViz(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    let t = 0;

    function draw() {
      const w = canvas.offsetWidth, h = canvas.offsetHeight;
      if (!w || !h) { animRef.current = requestAnimationFrame(draw); return; }
      canvas.width = w; canvas.height = h;
      const ctx = canvas.getContext('2d');
      ctx.fillStyle = '#0d0c0e'; ctx.fillRect(0, 0, w, h);

      const mid = h / 2;
      const chH = h / 2 - 4;

      if (!isPlaying) {
        ctx.beginPath(); ctx.strokeStyle = '#415e5540'; ctx.lineWidth = 1;
        ctx.moveTo(0, h*0.25); ctx.lineTo(w, h*0.25); ctx.stroke();
        ctx.beginPath();
        ctx.moveTo(0, h*0.75); ctx.lineTo(w, h*0.75); ctx.stroke();
        ctx.fillStyle = '#5b565e'; ctx.font = '9px -apple-system, sans-serif';
        ctx.textAlign = 'left'; ctx.fillText('L', 4, h*0.25 - 3);
        ctx.fillText('R', 4, h*0.75 - 3);
        return;
      }

      // L channel (top half)
      ctx.beginPath(); ctx.strokeStyle = '#6a988a'; ctx.lineWidth = 1.5;
      for (let x = 0; x < w; x++) {
        const phase = (x/w)*Math.PI*2*3.7 + t;
        const env = 0.6 + 0.3*Math.sin(t*0.2);
        const y = h*0.25 + (Math.sin(phase)*0.7 + Math.sin(phase*2.1)*0.3) * chH * env;
        x===0 ? ctx.moveTo(x,y) : ctx.lineTo(x,y);
      }
      ctx.stroke();

      // R channel (bottom half)
      ctx.beginPath(); ctx.strokeStyle = '#415e55'; ctx.lineWidth = 1.5;
      for (let x = 0; x < w; x++) {
        const phase = (x/w)*Math.PI*2*3.7 + t + 0.4;
        const env = 0.6 + 0.3*Math.sin(t*0.2 + 1.2);
        const y = h*0.75 + (Math.sin(phase)*0.7 + Math.sin(phase*2.1)*0.3) * chH * env;
        x===0 ? ctx.moveTo(x,y) : ctx.lineTo(x,y);
      }
      ctx.stroke();

      // Channel labels
      ctx.fillStyle = '#5b565e'; ctx.font = '9px -apple-system, sans-serif';
      ctx.textAlign = 'left'; ctx.fillText('L', 4, h*0.25 - 4);
      ctx.fillText('R', 4, h*0.75 - 4);

      // Center divider
      ctx.beginPath(); ctx.strokeStyle = '#2a282a'; ctx.lineWidth = 1;
      ctx.moveTo(0, mid); ctx.lineTo(w, mid); ctx.stroke();

      t += 0.06;
      animRef.current = requestAnimationFrame(draw);
    }

    draw();
    return () => cancelAnimationFrame(animRef.current);
  }, [isPlaying]);

  return (
    <div style={{height:70, flexShrink:0, borderTop:"1px solid #2a282a", background:"#0d0c0e"}}>
      <canvas ref={canvasRef} style={{width:"100%", height:"100%", display:"block"}}/>
    </div>
  );
}

Object.assign(window, { VisualizationStrip });
