from __future__ import annotations

import json
import math
import os
import shutil
import subprocess
import tempfile
import uuid
from pathlib import Path
from typing import Any

import fitz
import ezdxf
from fastapi import FastAPI, File, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

APP_DIR = Path(__file__).resolve().parent
UPLOAD_DIR = Path(os.getenv("BUILDFLOW_UPLOAD_DIR", APP_DIR / "uploads"))
UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
ODA_EXE = os.getenv("ODA_FILE_CONVERTER", "ODAFileConverter")

app = FastAPI(title="BuildFlow Nepal CAD Takeoff API", version="0.1.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:5173", "http://127.0.0.1:5173"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# In-memory MVP registry. Replace with database-backed project documents in the next slice.
DRAWINGS: dict[str, dict[str, Any]] = {}


class Calibration(BaseModel):
    measured_length: float = Field(gt=0, description="Length measured in drawing units/paper units")
    known_length_m: float = Field(gt=0, description="Known real-world length in metres")
    note: str = "User-provided scale calibration"


def _safe_name(name: str) -> str:
    return Path(name).name.replace("..", "_")


def _convert_dwg_to_dxf(source: Path, output_dir: Path) -> Path:
    """Convert DWG using ODA File Converter; fail clearly if it is not installed."""
    exe = shutil.which(ODA_EXE)
    if not exe:
        raise HTTPException(
            status_code=422,
            detail=("DWG conversion is not configured on this server. Install ODA File Converter "
                    "and set ODA_FILE_CONVERTER to its executable path, then retry. "
                    "You can upload a DXF export as a temporary alternative."),
        )
    in_dir = source.parent
    out_dir = output_dir / "converted"
    out_dir.mkdir(exist_ok=True)
    # ODA CLI: input folder, output folder, output version, output type, recurse, audit
    proc = subprocess.run(
        [exe, str(in_dir), str(out_dir), "ACAD2018", "DXF", "0", "1"],
        capture_output=True, text=True, timeout=180,
    )
    converted = out_dir / f"{source.stem}.dxf"
    if proc.returncode != 0 or not converted.exists():
        raise HTTPException(status_code=422, detail=f"DWG conversion failed: {proc.stderr[-1200:]}")
    return converted


def _dxf_takeoff(path: Path) -> list[dict[str, Any]]:
    doc = ezdxf.readfile(path)
    msp = doc.modelspace()
    items: list[dict[str, Any]] = []
    for ent in msp:
        typ = ent.dxftype()
        layer = ent.dxf.layer if ent.dxf.hasattr("layer") else "0"
        handle = ent.dxf.handle if ent.dxf.hasattr("handle") else None
        base = {"entity_type": typ, "entity_handle": handle, "layer": layer,
                "source_layout": "Model", "review_status": "needs_review"}
        try:
            if typ == "LINE":
                p1, p2 = ent.dxf.start, ent.dxf.end
                value = math.dist((p1.x, p1.y), (p2.x, p2.y))
                items.append({**base, "measurement_type": "length", "raw_value": value,
                              "unit": "drawing_unit", "method": "euclidean_line_length"})
            elif typ in ("LWPOLYLINE", "POLYLINE"):
                pts = [(p[0], p[1]) for p in ent.get_points()] if typ == "LWPOLYLINE" else [(v.dxf.location.x, v.dxf.location.y) for v in ent.vertices]
                if len(pts) >= 2:
                    length = sum(math.dist(pts[i], pts[i + 1]) for i in range(len(pts) - 1))
                    closed = bool(getattr(ent, "closed", False))
                    if closed:
                        length += math.dist(pts[-1], pts[0])
                    area = abs(ent.area) if closed and hasattr(ent, "area") else None
                    items.append({**base, "measurement_type": "polyline", "raw_length": length,
                                  "raw_area": area, "unit": "drawing_unit", "method": "vertex_segment_sum"})
            elif typ == "CIRCLE":
                r = float(ent.dxf.radius)
                items.append({**base, "measurement_type": "circle", "raw_radius": r,
                              "raw_circumference": 2 * math.pi * r, "raw_area": math.pi * r * r,
                              "unit": "drawing_unit", "method": "circle_geometry"})
            elif typ == "ARC":
                r = float(ent.dxf.radius)
                sweep = (float(ent.dxf.end_angle) - float(ent.dxf.start_angle)) % 360
                items.append({**base, "measurement_type": "arc", "raw_radius": r,
                              "raw_length": 2 * math.pi * r * sweep / 360,
                              "unit": "drawing_unit", "method": "arc_radius_and_sweep"})
        except Exception as exc:
            items.append({**base, "measurement_type": "unsupported_or_invalid",
                          "error": str(exc), "method": "entity_parse_error"})
    return items


def _pdf_inspect(path: Path) -> dict[str, Any]:
    doc = fitz.open(path)
    pages = []
    for i, page in enumerate(doc):
        rect = page.rect
        drawings = page.get_drawings()
        vector_paths = []
        for j, drawing in enumerate(drawings):
            rect_d = drawing.get("rect")
            vector_paths.append({
                "path_index": j,
                "bbox_points": [rect_d.x0, rect_d.y0, rect_d.x1, rect_d.y1] if rect_d else None,
                "item_count": len(drawing.get("items", [])),
                "type": drawing.get("type"),
                "fill": drawing.get("fill"),
                "color": drawing.get("color"),
                "review_status": "needs_review",
            })
        pages.append({"page": i + 1, "width_points": rect.width, "height_points": rect.height,
                      "text_excerpt": page.get_text()[:1200], "vector_path_count": len(vector_paths),
                      "vector_paths": vector_paths})
    return {"page_count": len(doc), "pages": pages,
            "note": "PDF vector paths are inventoried; semantic element recognition is not yet implemented."}


@app.get("/health")
def health():
    return {"ok": True, "service": "BuildFlow Nepal CAD Takeoff API", "version": "0.1.0"}


@app.post("/api/drawings/upload")
async def upload_drawing(file: UploadFile = File(...)):
    filename = _safe_name(file.filename or "drawing")
    ext = Path(filename).suffix.lower()
    if ext not in {".dwg", ".pdf", ".dxf"}:
        raise HTTPException(status_code=415, detail="Supported formats in this MVP: DWG, PDF, DXF.")
    drawing_id = str(uuid.uuid4())
    folder = UPLOAD_DIR / drawing_id
    folder.mkdir(parents=True)
    source = folder / filename
    data = await file.read()
    if len(data) > 100 * 1024 * 1024:
        shutil.rmtree(folder, ignore_errors=True)
        raise HTTPException(status_code=413, detail="Drawing exceeds the 100 MB MVP limit.")
    source.write_bytes(data)
    record: dict[str, Any] = {"id": drawing_id, "filename": filename, "format": ext[1:].upper(),
                              "size_bytes": len(data), "calibration": None, "takeoff": []}
    if ext == ".pdf":
        record["inspection"] = _pdf_inspect(source)
    else:
        dxf_path = source
        if ext == ".dwg":
            dxf_path = _convert_dwg_to_dxf(source, folder)
        try:
            record["takeoff"] = _dxf_takeoff(dxf_path)
        except Exception as exc:
            raise HTTPException(status_code=422, detail=f"Could not read CAD geometry: {exc}")
        record["converted_format"] = "DXF" if ext == ".dwg" else None
    DRAWINGS[drawing_id] = record
    return record


@app.post("/api/drawings/{drawing_id}/calibrate")
def calibrate(drawing_id: str, calibration: Calibration):
    record = DRAWINGS.get(drawing_id)
    if not record:
        raise HTTPException(status_code=404, detail="Drawing not found.")
    factor = calibration.known_length_m / calibration.measured_length
    record["calibration"] = {**calibration.model_dump(), "metres_per_drawing_unit": factor}
    # Convert known raw linear fields. Areas use factor squared.
    for item in record.get("takeoff", []):
        for raw_key, metric_key in (("raw_value", "length_m"), ("raw_length", "length_m"),
                                    ("raw_radius", "radius_m"), ("raw_circumference", "circumference_m")):
            if raw_key in item and isinstance(item[raw_key], (int, float)):
                item[metric_key] = item[raw_key] * factor
        if "raw_area" in item and isinstance(item["raw_area"], (int, float)):
            item["area_m2"] = item["raw_area"] * factor * factor
        item["calibration_applied"] = True
    return {"drawing_id": drawing_id, "calibration": record["calibration"], "takeoff": record.get("takeoff", [])}


@app.get("/api/drawings/{drawing_id}")
def get_drawing(drawing_id: str):
    record = DRAWINGS.get(drawing_id)
    if not record:
        raise HTTPException(status_code=404, detail="Drawing not found.")
    return record
