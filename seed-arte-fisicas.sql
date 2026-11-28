-- ============================================================
-- ARKANA V3 · Arte local para TODAS las cartas (solo visual).
--
-- `art` = nombre del arte empaquetado en la app (ArkanaMobile/src/assets/cards).
-- Las 33 cartas de V3 usan su propio arte; las 6 cartas físicas originales
-- se enlazan con el personaje de Godot equivalente, así su foto sale al
-- instante (sin descargarla de internet) y con marco de rareza.
-- No cambia ningún stat ni regla. Idempotente.
--
--   docker exec -i arkana_db psql -U arkana_admin -d arkana_db < seed-arte-fisicas.sql
-- ============================================================
BEGIN;

ALTER TABLE cards ADD COLUMN IF NOT EXISTS art VARCHAR(50);

-- Cartas V3: su arte es su slug
UPDATE cards SET art = slug WHERE slug IS NOT NULL AND art IS DISTINCT FROM slug;

-- Cartas físicas -> personaje de Godot
UPDATE cards c SET art = m.art
FROM (VALUES
  ('Pájaro de Fuego', 'fenix_igneo'),
  ('Rabito',          'conejo_lunar'),
  ('Oso PoderOSO',    'ursa_ambar'),
  ('Ballena',         'delfin_estelar'),
  ('Zorrito',         'zorro_carmesi'),
  ('Jeff',            'oso_polar_boreal')
) AS m(name, art)
WHERE c.name = m.name;

-- Misma rareza visual que su personaje de Godot
UPDATE cards c SET rarity = v.rarity
FROM cards v
WHERE c.slug IS NULL AND c.art IS NOT NULL AND v.slug = c.art;

-- Sin imágenes externas: el arte ya va dentro de la app
UPDATE cards SET image_url = NULL WHERE art IS NOT NULL;

COMMIT;

SELECT id, name, element, rarity, art FROM cards WHERE slug IS NULL ORDER BY id;
