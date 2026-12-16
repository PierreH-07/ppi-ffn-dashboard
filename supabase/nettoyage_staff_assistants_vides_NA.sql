-- ════════════════════════════════════════════════════════════════════
-- Natation artistique : suppression des cases « Entraîneur assistant » vides
-- dans staff_data (table ppi_nageurs).
-- Supabase → SQL Editor. Lancer d'abord l'ÉTAPE 1 seule, puis l'ÉTAPE 2.
--
-- Cible : fiches discipline = 'synchro' ; dans staff_data, éléments
--   type = 'Entraîneur assistant' ET nom vide (ou seulement des espaces).
-- Tout le reste de staff_data est conservé, dans le même ordre.
-- Toutes les versions (lignes) d'une même nageuse sont traitées.
-- ════════════════════════════════════════════════════════════════════

-- ── ÉTAPE 1 : contrôle (ne modifie rien) ─────────────────────────────
SELECT count(*) AS fiches_concernees,
       sum((SELECT count(*) FROM jsonb_array_elements(staff_data::jsonb) e
            WHERE e->>'type' = 'Entraîneur assistant'
              AND coalesce(btrim(e->>'nom'), '') = '')) AS cases_vides
FROM public.ppi_nageurs
WHERE discipline = 'synchro'
  AND jsonb_typeof(staff_data::jsonb) = 'array'
  AND EXISTS (SELECT 1 FROM jsonb_array_elements(staff_data::jsonb) e
              WHERE e->>'type' = 'Entraîneur assistant'
                AND coalesce(btrim(e->>'nom'), '') = '');

-- ── ÉTAPE 2 : suppression ────────────────────────────────────────────
BEGIN;

UPDATE public.ppi_nageurs
SET staff_data = coalesce(
      (SELECT jsonb_agg(e ORDER BY i)
       FROM jsonb_array_elements(staff_data::jsonb) WITH ORDINALITY AS t(e, i)
       WHERE NOT (e->>'type' = 'Entraîneur assistant'
                  AND coalesce(btrim(e->>'nom'), '') = '')),
      '[]'::jsonb)
WHERE discipline = 'synchro'
  AND jsonb_typeof(staff_data::jsonb) = 'array'
  AND EXISTS (SELECT 1 FROM jsonb_array_elements(staff_data::jsonb) e
              WHERE e->>'type' = 'Entraîneur assistant'
                AND coalesce(btrim(e->>'nom'), '') = '');

COMMIT;

-- Contrôle après : relancer l'ÉTAPE 1 → attendu 0 fiche, cases_vides vide.

-- ════════════════════════════════════════════════════════════════════
-- 2e passe (2026-12-16) : cases sans fonction ET sans nom.
-- Une fonction vide s'affiche « Entraîneur assistant » dans le questionnaire
-- (1re option de la liste). Contrôle du 2026-12-16 : 496 cases, 39 fiches.
-- ════════════════════════════════════════════════════════════════════

-- ── ÉTAPE 3 : suppression ────────────────────────────────────────────
BEGIN;

UPDATE public.ppi_nageurs
SET staff_data = coalesce(
      (SELECT jsonb_agg(e ORDER BY i)
       FROM jsonb_array_elements(staff_data::jsonb) WITH ORDINALITY AS t(e, i)
       WHERE NOT (coalesce(btrim(e->>'type'), '') = ''
                  AND coalesce(btrim(e->>'nom'), '') = '')),
      '[]'::jsonb)
WHERE discipline = 'synchro'
  AND jsonb_typeof(staff_data::jsonb) = 'array'
  AND EXISTS (SELECT 1 FROM jsonb_array_elements(staff_data::jsonb) e
              WHERE coalesce(btrim(e->>'type'), '') = ''
                AND coalesce(btrim(e->>'nom'), '') = '');

COMMIT;

-- ── Contrôle après (attendu : aucune ligne) ──────────────────────────
SELECT coalesce(e->>'type', '(absent)') AS fonction_enregistree,
       count(*) AS cases_vides,
       count(DISTINCT p.id) AS fiches
FROM public.ppi_nageurs p,
     jsonb_array_elements(p.staff_data::jsonb) e
WHERE p.discipline = 'synchro'
  AND jsonb_typeof(p.staff_data::jsonb) = 'array'
  AND coalesce(btrim(e->>'nom'), '') = ''
GROUP BY 1;
