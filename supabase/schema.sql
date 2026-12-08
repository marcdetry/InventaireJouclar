-- =====================================================================
--  Inventaire Adrienne Jouclard — base de données Supabase
--  À coller en une fois dans Supabase > SQL Editor > New query > Run.
--  Le script peut être relancé sans risque (il ne supprime aucune donnée).
-- =====================================================================

-- 1. Profils des utilisateurs ------------------------------------------
create table if not exists public.profils (
  id           uuid primary key references auth.users(id) on delete cascade,
  email        text not null,
  nom          text not null default '',
  organisation text not null default '',
  adresse      text not null default '',
  tel          text not null default '',
  motif        text not null default '',
  anonyme      boolean not null default false,
  role         text check (role in ('admin','saisie','lecture')),
  statut       text not null default 'en_attente'
               check (statut in ('en_attente','actif','suspendu','refuse')),
  cree_le      timestamptz not null default now(),
  valide_le    timestamptz
);

-- Adresse postale (ajoutée aux bases déjà installées)
alter table public.profils add column if not exists adresse text not null default '';
-- Case « Anonyme » (vrai / faux, ajoutée aux bases déjà installées)
alter table public.profils add column if not exists anonyme boolean not null default false;

-- 2. Fiches des œuvres (toutes les rubriques sont rangées dans "data") --
create table if not exists public.oeuvres (
  id          uuid primary key default gen_random_uuid(),
  data        jsonb not null default '{}'::jsonb,
  cree_le     timestamptz not null default now(),
  cree_par    uuid references auth.users(id) on delete set null,
  modifie_le  timestamptz not null default now(),
  modifie_par uuid references auth.users(id) on delete set null
);

-- Auteur de la fiche (ajouté aux bases déjà installées)
alter table public.oeuvres add column if not exists cree_par uuid references auth.users(id) on delete set null;
create index if not exists oeuvres_cree_par_idx on public.oeuvres (cree_par);

-- 3. Fonctions de contrôle des droits ----------------------------------
create or replace function public.mon_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.profils where id = auth.uid() and statut = 'actif'
$$;

create or replace function public.est_autorise() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.mon_role() is not null, false)
$$;

create or replace function public.peut_modifier() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.mon_role() in ('admin','saisie'), false)
$$;

create or replace function public.est_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.mon_role() = 'admin', false)
$$;

-- Peut-on gérer (photos, modification, suppression) la fiche portant cet identifiant ?
-- Oui pour l'administratrice ; oui pour un compte "saisie" si la fiche est la sienne
-- ou si elle n'existe pas encore (nouvelle fiche en cours de création).
create or replace function public.peut_gerer_oeuvre(oeuvre text) returns boolean
language sql stable security definer set search_path = public as $$
  select public.est_admin() or (public.peut_modifier() and not exists (
    select 1 from public.oeuvres o
    where o.id::text = oeuvre and o.cree_par is distinct from auth.uid()))
$$;

revoke all on function public.mon_role(), public.est_autorise(), public.peut_modifier(), public.est_admin(), public.peut_gerer_oeuvre(text) from public, anon;
grant execute on function public.mon_role(), public.est_autorise(), public.peut_modifier(), public.est_admin(), public.peut_gerer_oeuvre(text) to authenticated;

-- 4. Création automatique du profil à l'inscription (statut "en attente")
create or replace function public.nouveau_profil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profils (id, email, nom, organisation, adresse, tel, motif, anonyme)
  values (new.id, new.email,
          left(coalesce(new.raw_user_meta_data->>'nom', ''), 200),
          left(coalesce(new.raw_user_meta_data->>'organisation', ''), 200),
          left(coalesce(new.raw_user_meta_data->>'adresse', ''), 500),
          left(coalesce(new.raw_user_meta_data->>'tel', ''), 100),
          left(coalesce(new.raw_user_meta_data->>'motif', ''), 2000),
          coalesce(new.raw_user_meta_data->>'anonyme', '') = 'true')
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.nouveau_profil();

-- Garde-fou : seule l'administratrice peut changer un rôle ou un statut,
-- et elle ne peut pas retirer ses propres droits par erreur.
create or replace function public.protege_profil() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;   -- éditeur SQL de Supabase
  if not public.est_admin() then
    raise exception 'Action réservée à l''administratrice';
  end if;
  if new.id = auth.uid() and (new.role is distinct from 'admin' or new.statut <> 'actif') then
    raise exception 'Vous ne pouvez pas retirer vos propres droits d''administratrice';
  end if;
  new.id := old.id; new.email := old.email;
  return new;
end $$;

drop trigger if exists protege_profil on public.profils;
create trigger protege_profil before update on public.profils
  for each row execute function public.protege_profil();

-- Auteur, date de création, date de modification remplis automatiquement.
-- L'auteur d'une fiche ne peut pas être changé depuis l'application
-- (seulement depuis l'éditeur SQL de Supabase).
create or replace function public.horodate_oeuvre() returns trigger
language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    new.cree_par := coalesce(auth.uid(), new.cree_par);
    new.cree_le  := now();
  elsif auth.uid() is not null then
    new.cree_par := old.cree_par;
    new.cree_le  := old.cree_le;
  end if;
  new.modifie_le  := now();
  new.modifie_par := auth.uid();
  return new;
end $$;

drop trigger if exists horodate_oeuvre on public.oeuvres;
create trigger horodate_oeuvre before insert or update on public.oeuvres
  for each row execute function public.horodate_oeuvre();

-- Fiches existantes sans auteur : on retient la dernière personne qui les a
-- enregistrées. (Les fiches sans auteur connu restent modifiables par
-- l'administratrice uniquement.)
alter table public.oeuvres disable trigger horodate_oeuvre;
update public.oeuvres set cree_par = modifie_par where cree_par is null and modifie_par is not null;
alter table public.oeuvres enable trigger horodate_oeuvre;

-- 5. Règles d'accès (Row Level Security) -------------------------------
alter table public.profils enable row level security;
alter table public.oeuvres enable row level security;

drop policy if exists "profil: lire le sien ou admin" on public.profils;
create policy "profil: lire le sien ou admin" on public.profils
  for select to authenticated using (id = auth.uid() or public.est_admin());

drop policy if exists "profil: admin modifie" on public.profils;
create policy "profil: admin modifie" on public.profils
  for update to authenticated using (public.est_admin()) with check (public.est_admin());

drop policy if exists "oeuvres: lecture autorisés" on public.oeuvres;
create policy "oeuvres: lecture autorisés" on public.oeuvres
  for select to authenticated using (public.est_autorise());

drop policy if exists "oeuvres: ajout" on public.oeuvres;
create policy "oeuvres: ajout" on public.oeuvres
  for insert to authenticated with check (public.peut_modifier());

-- Modification et suppression : l'administratrice pour toutes les fiches,
-- un compte "saisie" seulement pour les fiches qu'il a créées.
drop policy if exists "oeuvres: modification" on public.oeuvres;
create policy "oeuvres: modification" on public.oeuvres
  for update to authenticated
  using (public.est_admin() or (public.peut_modifier() and cree_par = auth.uid()))
  with check (public.est_admin() or (public.peut_modifier() and cree_par = auth.uid()));

drop policy if exists "oeuvres: suppression" on public.oeuvres;
create policy "oeuvres: suppression" on public.oeuvres
  for delete to authenticated
  using (public.est_admin() or (public.peut_modifier() and cree_par = auth.uid()));

-- Accès par l'application (obligatoire sur les projets Supabase récents).
-- Rien n'est ouvert aux visiteurs non connectés ("anon").
revoke all on public.profils, public.oeuvres from anon;
grant select, update on public.profils to authenticated;
grant select, insert, update, delete on public.oeuvres to authenticated;

-- 6. Photos (Storage) ---------------------------------------------------
-- Chaque photo est rangée dans un dossier portant l'identifiant de sa fiche :
-- on applique donc la même règle que pour la fiche elle-même.
insert into storage.buckets (id, name, public)
values ('photos', 'photos', false)
on conflict (id) do update set public = false;

drop policy if exists "photos: lecture autorisés" on storage.objects;
create policy "photos: lecture autorisés" on storage.objects
  for select to authenticated using (bucket_id = 'photos' and public.est_autorise());

drop policy if exists "photos: ajout" on storage.objects;
create policy "photos: ajout" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'photos' and public.peut_gerer_oeuvre((storage.foldername(name))[1]));

drop policy if exists "photos: modification" on storage.objects;
create policy "photos: modification" on storage.objects
  for update to authenticated
  using (bucket_id = 'photos' and public.peut_gerer_oeuvre((storage.foldername(name))[1]))
  with check (bucket_id = 'photos' and public.peut_gerer_oeuvre((storage.foldername(name))[1]));

drop policy if exists "photos: suppression" on storage.objects;
create policy "photos: suppression" on storage.objects
  for delete to authenticated
  using (bucket_id = 'photos' and public.peut_gerer_oeuvre((storage.foldername(name))[1]));

-- 7. Mise à jour en direct entre utilisateurs (facultatif) -------------
do $$ begin
  alter publication supabase_realtime add table public.oeuvres;
exception when others then null;
end $$;

-- =====================================================================
--  APRÈS avoir créé VOTRE compte dans l'application, lancez UNE FOIS
--  la ligne ci-dessous (avec votre adresse) pour devenir administratrice :
--
--  update public.profils set role = 'admin', statut = 'actif', valide_le = now()
--  where email = 'votre.adresse@exemple.be';
-- =====================================================================
