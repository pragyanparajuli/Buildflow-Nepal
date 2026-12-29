import React, { useState } from 'react';
import { createRoot } from 'react-dom/client';
import { FileUp, HardHat, Ruler, ShieldCheck } from 'lucide-react';
import './style.css';

type Drawing = { id: string; filename: string; format: string; size_bytes: number; takeoff?: any[]; inspection?: any; calibration?: any };
const API = import.meta.env.VITE_API_URL || 'http://127.0.0.1:8000';

function App() {
  const [file, setFile] = useState<File | null>(null);
  const [drawing, setDrawing] = useState<Drawing | null>(null);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  const [measured, setMeasured] = useState('');
  const [known, setKnown] = useState('');
  async function upload() {
    if (!file) return;
    setBusy(true); setError(''); setDrawing(null);
    const body = new FormData(); body.append('file', file);
    try {
      const res = await fetch(`${API}/api/drawings/upload`, { method: 'POST', body });
      const data = await res.json(); if (!res.ok) throw new Error(data.detail || 'Upload failed');
      setDrawing(data);
    } catch (e: any) { setError(e.message || 'Could not connect to the takeoff service.'); }
    finally { setBusy(false); }
  }
  async function calibrate() {
    if (!drawing || !measured || !known) return;
    setBusy(true); setError('');
    try {
      const res = await fetch(`${API}/api/drawings/${drawing.id}/calibrate`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ measured_length: Number(measured), known_length_m: Number(known) }) });
      const data = await res.json(); if (!res.ok) throw new Error(data.detail || 'Calibration failed');
      setDrawing({ ...drawing, takeoff: data.takeoff, calibration: data.calibration });
    } catch (e: any) { setError(e.message); } finally { setBusy(false); }
  }
  const items = drawing?.takeoff || [];
  return <main>
    <header><div className="brand"><span className="mark"><HardHat size={23}/></span><div><b>BuildFlow Nepal</b><small>Construction project workspace</small></div></div><span className="tag">CAD TAKEOFF · MVP</span></header>
    <section className="hero"><div><p className="eyebrow">DRAWING → QUANTITIES → BOQ</p><h1>Measure with confidence.<br/><em>Build with control.</em></h1><p className="sub">Start a drawing takeoff from DWG or PDF. Review every extracted measurement before it becomes part of your estimate.</p></div><div className="hero-icon"><Ruler size={58}/></div></section>
    <section className="panel"><div className="panel-head"><div><h2>1. Upload a drawing</h2><p>DWG and PDF are the priority formats. DXF is accepted for CAD testing.</p></div><span className="step">01 / INPUT</span></div>
      <label className="drop"><FileUp size={26}/><b>{file ? file.name : 'Choose a drawing file'}</b><small>DWG, PDF or DXF · up to 100 MB</small><input type="file" accept=".dwg,.pdf,.dxf" onChange={e => setFile(e.target.files?.[0] || null)}/></label>
      <button disabled={!file || busy} onClick={upload}>{busy ? 'Processing…' : 'Upload and inspect drawing'}</button>
      {error && <p className="error">{error}</p>}
    </section>
    {drawing && <>
      <section className="panel"><div className="panel-head"><div><h2>2. Drawing inspection</h2><p>{drawing.filename} · {drawing.format} · {(drawing.size_bytes / 1024 / 1024).toFixed(2)} MB</p></div><span className="step">02 / REVIEW</span></div>
        {drawing.format === 'PDF' ? <><div className="notice">PDF detected. Page sizes and vector paths have been inventoried. Scale must be calibrated before converting measurements to metres.</div>{drawing.inspection?.pages?.map((p: any) => <div className="page" key={p.page}><b>Page {p.page}</b><span>{p.width_points.toFixed(0)} × {p.height_points.toFixed(0)} pt</span><span>{p.vector_path_count} vector paths</span></div>)}</> : <><div className="notice">CAD geometry read. Items below are raw geometric measurements, not yet classified as walls, beams, slabs or other building elements.</div><p className="metric">{items.length} measurable / inventoried entities</p></>}
      </section>
      {drawing.format !== 'PDF' && <section className="panel"><div className="panel-head"><div><h2>3. Calibrate drawing scale</h2><p>Measure a known line in the drawing, then enter its real-world length.</p></div><span className="step">03 / SCALE</span></div><div className="fields"><label>Measured drawing length<input value={measured} onChange={e => setMeasured(e.target.value)} type="number" min="0" placeholder="e.g. 250"/></label><label>Known real length (metres)<input value={known} onChange={e => setKnown(e.target.value)} type="number" min="0" placeholder="e.g. 5"/></label></div><button disabled={busy || !measured || !known} onClick={calibrate}>Apply calibration</button>{drawing.calibration && <p className="success">Scale applied: {drawing.calibration.metres_per_drawing_unit.toFixed(6)} metres per drawing unit.</p>}</section>}
      {items.length > 0 && <section className="panel"><div className="panel-head"><div><h2>4. Extracted geometry</h2><p>Source handles and layers are retained for audit and review.</p></div><span className="step">04 / TAKEOFF</span></div><div className="table-wrap"><table><thead><tr><th>Entity</th><th>Layer</th><th>Measurement</th><th>Source handle</th><th>Status</th></tr></thead><tbody>{items.slice(0, 150).map((x: any, i: number) => <tr key={i}><td>{x.entity_type}</td><td>{x.layer}</td><td>{x.length_m != null ? `${x.length_m.toFixed(3)} m` : x.raw_length != null ? `${x.raw_length.toFixed(3)} drawing units` : x.raw_value != null ? `${x.raw_value.toFixed(3)} drawing units` : x.area_m2 != null ? `${x.area_m2.toFixed(3)} m²` : '—'}</td><td>{x.entity_handle || '—'}</td><td><span className="review">Needs review</span></td></tr>)}</tbody></table></div></section>}
    </>}
    <footer><ShieldCheck size={16}/> No automatic dimension guessing. Measurements remain preliminary until reviewed by a qualified engineer.</footer>
  </main>;
}

createRoot(document.getElementById('root')!).render(<App/>);
