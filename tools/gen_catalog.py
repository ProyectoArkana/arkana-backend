"""Convierte las cartas de Godot (resources/cards/*.tres) al catálogo de Arkana JS.

Godot solo aporta lo VISUAL e identidad (slug, nombre, rareza, lore, ilustración y
parámetros de animación). Las reglas de combate son las del motor JS
(services/match-service/src/game/engine.js), así que los campos que ese motor usa
(element de 5 valores, mana, speed, skill_mana_cost, skill_power) se derivan aquí
con fórmulas fijas y deterministas, dentro de la escala de seed-cartas.sql.

Uso: python3 -I gen_catalog.py <ruta_godot_arkana> <salida_sql> <salida_json_anim>
"""
import json
import re
import sys
from pathlib import Path

# 17 elementos de Godot -> 5 elementos del MVP (enum element_type)
ELEMENT_MAP = {
    "Fuego": "FUEGO", "Sol": "FUEGO",
    "Agua": "AGUA", "Hielo": "AGUA", "Cosmos": "AGUA",
    "Tierra": "TIERRA", "Luna": "TIERRA", "Arcano": "TIERRA",
    "Viento": "AIRE", "Aire": "AIRE", "Éter": "AIRE", "Sombra": "AIRE",
    "Naturaleza": "PLANTA", "Vida": "PLANTA", "Pantano": "PLANTA",
    "Veneno": "PLANTA", "Aura": "PLANTA",
}


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def skill_power(kind, p):
    # Escala JS 18-26. El tipo de habilidad de Godot solo sirve para repartir el poder.
    if kind == "strike":
        v = 18 + round(p * 4)
    elif kind == "rage":
        v = 16 + round(p * 8)
    elif kind == "shatter":
        v = 12 + round(p * 9)
    elif kind == "drain":
        v = 10 + round(p * 9)
    elif kind == "stun":
        v = 20
    else:  # heal
        v = 18 + round((p - 0.3) * 25)
    return clamp(v, 18, 26)


def parse(path):
    text = path.read_text(encoding="utf-8")

    def g(key):
        m = re.search(rf"^{key} = (.*)$", text, re.M)
        if not m:
            return None
        raw = m.group(1).strip()
        return json.loads(raw) if raw.startswith('"') else float(raw) if "." in raw else int(raw)

    return {k: g(k) for k in ("id", "display_name", "hp", "attack", "defense", "rarity",
                               "element", "ability_name", "ability_type", "ability_power", "lore")}


def derive(c):
    hp, atk, de, rar = c["hp"], c["attack"], c["defense"], c["rarity"]
    sp = skill_power(c["ability_type"], c["ability_power"])
    return {
        "slug": c["id"],
        "name": c["display_name"],
        "element": ELEMENT_MAP[c["element"]],
        "hp": hp,
        "mana": 3 + min(2, rar),  # 3-5
        "attack": atk,
        "defense": de,
        "speed": clamp(round(100 - (hp - 95) * 1.1 - (de - 7) * 2 + (atk - 17) * 2), 25, 100),
        "skill_name": c["ability_name"],
        "skill_mana_cost": 3 if sp >= 24 else 2 if sp >= 21 else 1,
        "skill_power": sp,
        "rarity": rar,
        "lore": c["lore"] or "",
    }


def q(s):
    return "'" + str(s).replace("'", "''") + "'"


def main():
    root, out_sql, out_anim = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
    cards = [derive(parse(p)) for p in sorted((root / "resources/cards").glob("*.tres"))]

    cols = ["slug", "name", "element", "hp", "mana", "attack", "defense", "speed",
            "skill_name", "skill_mana_cost", "skill_power", "rarity", "lore"]
    rows = []
    for c in cards:
        vals = [q(c[k]) if isinstance(c[k], str) else str(c[k]) for k in cols]
        rows.append("  (" + ", ".join(vals) + ")")
    updates = ",\n  ".join(f"{k} = EXCLUDED.{k}" for k in cols if k != "slug")

    sql = f"""-- ============================================================
-- ARKANA V3: 33 cartas migradas desde Godot (Proyecto_ARKANA_V3).
-- GENERADO por tools/gen_catalog.py, no editar a mano.
--
-- Godot aporta solo identidad y visual (slug -> ilustración en la app, rareza, lore).
-- Los 17 elementos de Godot se agrupan en los 5 del MVP y los stats que usa el motor
-- JS (maná, velocidad, costo y poder de habilidad) se derivan en la escala del juego.
-- Idempotente: se puede ejecutar varias veces.
--
--   docker exec -i arkana_db psql -U arkana_admin -d arkana_db < seed-cartas-v3.sql
--
-- Las cartas nuevas no traen chip: vincúlalos con  npm run tag:register
-- ============================================================
BEGIN;

-- Columnas visuales (para bases creadas antes de esta versión)
ALTER TABLE cards ADD COLUMN IF NOT EXISTS slug   VARCHAR(50);
ALTER TABLE cards ADD COLUMN IF NOT EXISTS rarity SMALLINT NOT NULL DEFAULT 0;
ALTER TABLE cards ADD COLUMN IF NOT EXISTS lore   TEXT;
DO $$ BEGIN
  ALTER TABLE cards ADD CONSTRAINT cards_rarity_check CHECK (rarity BETWEEN 0 AND 3);
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;
CREATE UNIQUE INDEX IF NOT EXISTS idx_cards_slug ON cards (slug);

INSERT INTO cards
  ({", ".join(cols)})
VALUES
{",\n".join(rows)}
ON CONFLICT (name) DO UPDATE SET
  {updates};

COMMIT;
"""
    out_sql.write_text(sql, encoding="utf-8")

    # Parámetros de animación (solo visual). Se descartan los puntos de malla de Godot.
    anim = {}
    for p in sorted((root / "resources/anim").glob("*.json")):
        d = json.loads(p.read_text(encoding="utf-8"))
        glows = [{"x": g[0], "y": g[1], "r": g[2], "color": g[3]} for g in d.get("glows", [])]
        anim[p.stem] = {
            "aura": d.get("aura", [1, 1, 1]),
            "auraAlpha": d.get("aura_a", 0.6),
            "breath": d.get("breath", 0.01),
            "shine": d.get("shine", 0.3),
            "glows": glows,
            "particles": d.get("particles"),
            "bbox": d.get("bbox"),
        }
    out_anim.write_text(json.dumps(anim, ensure_ascii=False, indent=1), encoding="utf-8")

    from collections import Counter
    print("cartas:", len(cards), dict(Counter(c["element"] for c in cards)))
    for c in cards:
        print(f'{c["slug"]:20} {c["element"]:7} hp{c["hp"]} m{c["mana"]} atk{c["attack"]} def{c["defense"]} '
              f'spd{c["speed"]} sp{c["skill_power"]} cost{c["skill_mana_cost"]} r{c["rarity"]}')


if __name__ == "__main__":
    main()
