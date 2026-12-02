-- ════════════════════════════════════════════════════════════════════
-- Entraîneur national eau libre : lecture des fiches natation course en plus
-- (Supabase → SQL Editor → coller → Run). À lancer APRÈS ajout_v3_double_projet.sql. Idempotent.
--
-- Règle : un compte entraineur_national de discipline 'eau-libre' voit aussi toutes les fiches
-- 'natation-bassin' (discipline OU discipline_2), avec leur carnet de bord et leurs données V3
-- (ppi_v3_liste / ppi_v3_analyse suivent déjà les règles de ppi_nageurs).
-- Les autres rôles et disciplines sont inchangés. Pas de droit de suppression.
-- ════════════════════════════════════════════════════════════════════
BEGIN;

-- 1. Disciplines visibles par le compte connecté
CREATE OR REPLACE FUNCTION public.ppi_disciplines_visibles() RETURNS text[]
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE
    WHEN public.ppi_discipline() IS NULL THEN ARRAY[]::text[]
    WHEN public.ppi_discipline() = 'eau-libre' THEN ARRAY['eau-libre', 'natation-bassin']
    ELSE ARRAY[public.ppi_discipline()]
  END
$$;
REVOKE ALL ON FUNCTION public.ppi_disciplines_visibles() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.ppi_disciplines_visibles() TO authenticated;

-- 2. Lecture des fiches (règle de ajout_v3_double_projet.sql, liste de disciplines)
DROP POLICY IF EXISTS ppi_select_selon_role ON public.ppi_nageurs;
CREATE POLICY ppi_select_selon_role ON public.ppi_nageurs
  FOR SELECT TO authenticated
  USING (
    (SELECT public.ppi_role()) = 'dtn'
    OR (
      (SELECT public.ppi_role()) = 'entraineur_national'
      AND (discipline = ANY ((SELECT public.ppi_disciplines_visibles()))
           OR discipline_2 = ANY ((SELECT public.ppi_disciplines_visibles())))
    )
    OR (
      (SELECT public.ppi_role()) = 'entraineur'
      AND (
        lower(trim(entraineur_email)) = lower(auth.jwt() ->> 'email')
        OR CASE WHEN jsonb_typeof(entraineurs_principaux) = 'array' THEN
             EXISTS (
               SELECT 1 FROM jsonb_array_elements(entraineurs_principaux) e
               WHERE lower(trim(e ->> 'email')) = lower(auth.jwt() ->> 'email')
             )
           ELSE false END
      )
    )
  );

-- 3. Carnet de bord : même règle
CREATE OR REPLACE FUNCTION public.ppi_peut_lire_fiche(p_fiche_id text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.ppi_nageurs f
    WHERE f.id::text = p_fiche_id
      AND (
        public.ppi_role() = 'dtn'
        OR (public.ppi_role() = 'entraineur_national'
            AND (f.discipline = ANY (public.ppi_disciplines_visibles())
                 OR f.discipline_2 = ANY (public.ppi_disciplines_visibles())))
        OR (public.ppi_role() = 'entraineur' AND public.ppi_est_entraineur_principal(p_fiche_id))
      )
  )
$$;

COMMIT;

-- ── Contrôle (à lancer après, et à me renvoyer) ───────────────────────
-- Nombre de fiches visibles par chaque entraîneur national, selon la nouvelle règle
SELECT u.discipline,
       (SELECT count(*) FROM public.ppi_nageurs n
         WHERE n.discipline = ANY (CASE WHEN u.discipline = 'eau-libre' THEN ARRAY['eau-libre','natation-bassin'] ELSE ARRAY[u.discipline] END)
            OR n.discipline_2 = ANY (CASE WHEN u.discipline = 'eau-libre' THEN ARRAY['eau-libre','natation-bassin'] ELSE ARRAY[u.discipline] END)) AS fiches_visibles
FROM public.utilisateurs u WHERE u.role = 'entraineur_national' ORDER BY u.discipline;

SELECT policyname, qual LIKE '%ppi_disciplines_visibles%' AS nouvelle_regle
FROM pg_policies WHERE tablename = 'ppi_nageurs' AND policyname = 'ppi_select_selon_role';
