-- ============================================================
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
  (slug, name, element, hp, mana, attack, defense, speed, skill_name, skill_mana_cost, skill_power, rarity, lore)
VALUES
  ('aguila_escarlata', 'Águila Escarlata', 'AIRE', 100, 3, 23, 8, 100, 'Picado Rojo', 3, 24, 0, 'Desciende como un cometa carmesí sobre sus presas.'),
  ('buho_carmesi', 'Búho Carmesí', 'AIRE', 105, 4, 22, 10, 93, 'Mirada Hipnótica', 1, 20, 1, 'Sus ojos rojos ven los hilos del destino y los detienen.'),
  ('buho_niveo', 'Búho Níveo', 'AGUA', 108, 5, 23, 11, 90, 'Ala Gélida', 2, 22, 2, 'Sus alas congelan el tiempo y quiebran toda defensa.'),
  ('cabra_rosada', 'Cabra Rosada', 'PLANTA', 112, 3, 21, 10, 83, 'Lana Vital', 2, 21, 0, 'Trepa por los anillos de los planetas y siempre sonríe, incluso en plena tormenta solar.'),
  ('caiman_acido', 'Caimán Ácido', 'PLANTA', 130, 3, 20, 13, 56, 'Mordida Corrosiva', 2, 21, 0, 'Sus mandíbulas disuelven incluso la armadura de los dioses.'),
  ('ciervo_del_alba', 'Ciervo del Alba', 'PLANTA', 118, 5, 21, 11, 75, 'Renacer del Alba', 1, 18, 3, 'Donde pisa florece el amanecer. Sus astas sostienen la primavera.'),
  ('cobra_violeta', 'Cobra Violeta', 'PLANTA', 105, 5, 23, 10, 95, 'Veneno Astral', 2, 22, 2, 'Su mirada hipnotiza a quien cruza el velo entre los mundos.'),
  ('colibri_jade', 'Colibrí de Jade', 'AIRE', 98, 3, 23, 7, 100, 'Aguijón Veloz', 3, 25, 0, 'Tan veloz que su sombra llega después que su golpe.'),
  ('conejo_lunar', 'Conejo Lunar', 'TIERRA', 112, 3, 21, 10, 83, 'Luz de Luna', 1, 18, 0, 'Guardián de los claros de luna. Sus largas orejas escuchan los susurros del cosmos.'),
  ('cuervo_granate', 'Cuervo Granate', 'AIRE', 112, 3, 23, 11, 85, 'Graznido Oscuro', 2, 21, 0, 'Su graznido resquebraja escudos y voluntades.'),
  ('delfin_estelar', 'Delfín Estelar', 'AGUA', 108, 4, 22, 9, 92, 'Sonar Aturdidor', 1, 20, 1, 'Nada entre corrientes de nebulosa; su canto marca el rumbo de las constelaciones perdidas.'),
  ('elefante_dorado', 'Elefante Dorado', 'TIERRA', 150, 4, 19, 13, 31, 'Pisada Sísmica', 2, 22, 1, 'Cada paso hace temblar el firmamento.'),
  ('fenix_igneo', 'Fénix Ígneo', 'FUEGO', 108, 5, 23, 10, 92, 'Renacer en Llamas', 1, 20, 3, 'Nace de la última llama de una estrella moribunda y se consume solo para renacer más brillante.'),
  ('foca_lunar', 'Foca Lunar', 'AGUA', 125, 3, 18, 12, 59, 'Marea Plateada', 1, 18, 0, 'Nada entre mareas de luz y devuelve la calma a los heridos.'),
  ('jabali_jade', 'Jabalí de Jade', 'PLANTA', 118, 4, 22, 11, 77, 'Colmillo de Jade', 2, 21, 1, 'Sus colmillos brillan con jade vivo; donde los clava, la roca se quiebra.'),
  ('jaguar_supernova', 'Jaguar Supernova', 'FUEGO', 102, 5, 24, 9, 100, 'Salto Cometa', 3, 24, 2, 'Cada una de sus manchas es una explosión estelar que nunca se apagó.'),
  ('kiwi_musgo', 'Kiwi Musgo', 'PLANTA', 115, 3, 18, 11, 72, 'Brote Vital', 1, 19, 0, 'Pequeño, redondo y testarudo. Del musgo nace su fuerza.'),
  ('leon_corona', 'León Corona Nova', 'FUEGO', 118, 5, 23, 11, 79, 'Rugido Solar', 3, 25, 3, 'Rey de la constelación del León. Su melena es un eclipse viviente.'),
  ('lince_rosa', 'Lince Fantasma', 'PLANTA', 100, 3, 21, 9, 98, 'Garra Fantasma', 3, 25, 0, 'Se desvanece entre el polvo estelar antes de atacar.'),
  ('llama_nimbus', 'Llama Nimbus', 'AIRE', 125, 3, 17, 12, 57, 'Calma Etérea', 1, 19, 0, 'Su lana de nube arrulla incluso a los titanes.'),
  ('lobo_magma', 'Lobo Magma', 'FUEGO', 112, 4, 23, 10, 87, 'Aullido Ígneo', 2, 22, 1, 'Aúlla a la luna hasta que el cielo arde con su furia.'),
  ('medusa_nebulosa', 'Medusa Nebulosa', 'AGUA', 105, 4, 22, 9, 95, 'Descarga Astral', 1, 20, 1, 'Flota entre nebulosas y paraliza con su luz errante.'),
  ('murcielago_aurora', 'Murciélago Aurora', 'AIRE', 108, 3, 22, 9, 92, 'Sed Nocturna', 2, 22, 0, 'Vuela bajo las auroras y bebe la luz de sus rivales.'),
  ('oso_polar_boreal', 'Oso Polar Boreal', 'AGUA', 118, 5, 21, 11, 75, 'Garra Glacial', 3, 25, 2, 'Cachorro de las auroras eternas. Su pelaje guarda el frío del vacío entre las estrellas.'),
  ('pavo_real_arcano', 'Pavo Real Arcano', 'TIERRA', 104, 5, 22, 11, 92, 'Mil Ojos', 3, 24, 2, 'Cada pluma es un ojo que observa un universo distinto.'),
  ('pinguino_austral', 'Pingüino Austral', 'AGUA', 106, 3, 21, 10, 90, 'Marcha Valiente', 2, 23, 0, 'Pequeño y valiente, se desliza sobre los hielos del sur del cielo.'),
  ('quetzal_esmeralda', 'Quetzal Esmeralda', 'AIRE', 100, 4, 23, 9, 100, 'Vuelo Sagrado', 2, 21, 1, 'Su cola traza ríos de luz verde a través de la noche.'),
  ('rinoceronte_marfil', 'Rinoceronte Marfil', 'TIERRA', 126, 5, 20, 12, 62, 'Cuerno Quebrantador', 2, 23, 2, 'Una montaña de marfil estelar. Pocos han resistido el golpe de su cuerno.'),
  ('salamandra_rubi', 'Salamandra Rubí', 'FUEGO', 115, 3, 19, 10, 76, 'Piel Regenerante', 1, 19, 0, 'Renace de sus propias chispas cada vez que cae.'),
  ('toro_cobrizo', 'Toro Cobrizo', 'TIERRA', 116, 4, 20, 10, 77, 'Embestida Furiosa', 3, 24, 1, 'Nacido en una fragua estelar, embiste con la fuerza de un meteoro de cobre.'),
  ('tortuga_cosmica', 'Tortuga Cósmica', 'TIERRA', 135, 5, 17, 14, 42, 'Coraza de Estrellas', 1, 18, 2, 'Carga sobre su caparazón un mundo entero de luz.'),
  ('ursa_ambar', 'Ursa Ámbar', 'TIERRA', 128, 4, 20, 12, 60, 'Zarpazo Estelar', 3, 25, 1, 'Guardiana de las estrellas dormidas, su pelaje guarda el calor de un sol antiguo.'),
  ('zorro_carmesi', 'Zorro Carmesí', 'FUEGO', 106, 5, 23, 10, 94, 'Fuego Fatuo', 2, 22, 2, 'Su enorme cola deja una estela de brasas que ningún viento logra apagar.')
ON CONFLICT (name) DO UPDATE SET
  name = EXCLUDED.name,
  element = EXCLUDED.element,
  hp = EXCLUDED.hp,
  mana = EXCLUDED.mana,
  attack = EXCLUDED.attack,
  defense = EXCLUDED.defense,
  speed = EXCLUDED.speed,
  skill_name = EXCLUDED.skill_name,
  skill_mana_cost = EXCLUDED.skill_mana_cost,
  skill_power = EXCLUDED.skill_power,
  rarity = EXCLUDED.rarity,
  lore = EXCLUDED.lore;

COMMIT;
