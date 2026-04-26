// Sequence93 Design System — Shared App Data
// Fake module data for prototype demonstrations

const SAMPLE_TRACKS = [
  { id: 1, title: "Unreal II",          composer: "Purple Motion", duration: "03:42", format: "MOD", played: true  },
  { id: 2, title: "Second Reality",     composer: "Purple Motion", duration: "05:21", format: "MOD", played: true  },
  { id: 3, title: "Stardust Memories",  composer: "Skaven",        duration: "04:15", format: "MOD", played: false },
  { id: 4, title: "Galencia",           composer: "Necros",        duration: "03:58", format: "MOD", played: false },
  { id: 5, title: "Mechanisms of Action",composer: "Skaven",       duration: "05:03", format: "MOD", played: false },
  { id: 6, title: "Space Debris",       composer: "Spaceman",      duration: "02:47", format: "MOD", played: false },
  { id: 7, title: "Dreamscape",         composer: "Purple Motion", duration: "06:10", format: "MOD", played: false },
];

const SAMPLE_SAMPLES = [
  { num: "01", name: "bass_loop",    vol: 0.90, active: true  },
  { num: "02", name: "hihat_open",   vol: 0.55, active: false },
  { num: "03", name: "lead_synth",   vol: 0.75, active: true  },
  { num: "04", name: "pad_strings",  vol: 0.40, active: true  },
  { num: "05", name: "kick_drum",    vol: 0.85, active: false },
  { num: "06", name: "snare_hit",    vol: 0.60, active: false },
  { num: "07", name: "brass_stab",   vol: 0.30, active: true  },
  { num: "08", name: "arp_high",     vol: 0.50, active: false },
  { num: "09", name: "choir_ahh",    vol: 0.25, active: false },
  { num: "0A", name: "cymbal_open",  vol: 0.45, active: false },
  { num: "0B", name: "sub_bass",     vol: 0.70, active: false },
  { num: "0C", name: "flute_breath", vol: 0.20, active: false },
];

// Pattern data: 32 rows × 4 channels. Each cell: [note, sample, effect]
const NOTES = ["C-3","D-3","E-3","F-3","G-3","A-3","B-3","C-4","D-4","E-4","F-4","G-4","A-4","B-4","C-5","---"];
const EFFECTS = ["---","A06","1F0","1F3","2F0","300","400","500","A08","---","---","---","---","---","---","---"];

function makeCell(forceNote) {
  const note = forceNote || (Math.random() > 0.35 ? NOTES[Math.floor(Math.random()*15)] : "---");
  const sample = note === "---" ? "--" : String(Math.floor(Math.random()*7)+1).padStart(2,"0");
  const effect = note !== "---" && Math.random() > 0.6 ? EFFECTS[Math.floor(Math.random()*EFFECTS.length)] : "---";
  return [note, sample, effect];
}

const PATTERN_DATA = Array.from({length: 48}, (_, row) =>
  [makeCell(row===0?"C-3":null), makeCell(), makeCell(row===0?"E-3":null), makeCell()]
);

Object.assign(window, { SAMPLE_TRACKS, SAMPLE_SAMPLES, PATTERN_DATA });
