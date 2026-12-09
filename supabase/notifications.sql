-- =====================================================================
--  Inventaire Adrienne Jouclard — e-mails aux administrateurs :
--  chaque nouvelle demande d'accès et chaque nouvelle fiche créée.
--  À coller en une fois dans Supabase > SQL Editor > New query > Run.
--  Peut être relancé sans risque.
-- =====================================================================

create extension if not exists pg_net;      -- appels web depuis la base
create schema if not exists prive;          -- schéma non exposé à l'application
revoke all on schema prive from public, anon, authenticated;

-- 1. Réglages (adresse d'expéditeur et adresse du site) ----------------
create table if not exists prive.reglages (
  cle    text primary key,
  valeur text not null
);
revoke all on prive.reglages from public, anon, authenticated;

-- Enregistre la clé API Brevo dans le coffre-fort chiffré de Supabase (Vault)
create or replace function prive.definir_cle_brevo(cle text) returns text
language plpgsql security definer set search_path = '' as $$
declare sid uuid;
begin
  select id into sid from vault.secrets where name = 'brevo_api_key';
  if sid is null then
    perform vault.create_secret(trim(cle), 'brevo_api_key', 'Clé API Brevo — notifications inventaire');
  else
    perform vault.update_secret(sid, trim(cle));
  end if;
  return 'Clé Brevo enregistrée';
end $$;
revoke all on function prive.definir_cle_brevo(text) from public, anon, authenticated;

create or replace function prive.html(t text) returns text
language sql immutable as $$
  select replace(replace(replace(replace(coalesce(t,''),'&','&amp;'),'<','&lt;'),'>','&gt;'),'"','&quot;')
$$;

-- 2. Envoi de l'e-mail ---------------------------------------------------
drop function if exists prive.envoyer_aux_admins(text, text);
create or replace function prive.envoyer_aux_admins(sujet text, contenu_html text, sauf uuid default null) returns text
language plpgsql security definer set search_path = '' as $$
declare
  cle    text;
  exped  text;
  dest   jsonb;
begin
  select decrypted_secret into cle from vault.decrypted_secrets where name = 'brevo_api_key';
  select valeur into exped from prive.reglages where reglages.cle = 'expediteur';
  select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('email', p.email, 'name', nullif(p.nom, ''))))
    into dest
    from public.profils p where p.role = 'admin' and p.statut = 'actif'
     and (sauf is null or p.id <> sauf);

  if cle is null then return 'Clé Brevo manquante'; end if;
  if exped is null then return 'Adresse d''expéditeur manquante'; end if;
  if dest is null then return 'Aucun administrateur actif'; end if;

  perform net.http_post(
    url     := 'https://api.brevo.com/v3/smtp/email',
    headers := jsonb_build_object('api-key', cle, 'Content-Type', 'application/json', 'Accept', 'application/json'),
    body    := jsonb_build_object(
                 'sender', jsonb_build_object('name', 'Inventaire Jouclard', 'email', exped),
                 'to', dest,
                 'subject', sujet,
                 'htmlContent', contenu_html)
  );
  return 'E-mail mis en file d''envoi vers ' || jsonb_array_length(dest) || ' administrateur(s)';
end $$;
revoke all on function prive.envoyer_aux_admins(text, text, uuid) from public, anon, authenticated;

create or replace function prive.notifier_nouvelle_demande(uid uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
  p    public.profils;
  site text;
  lien text;
begin
  select * into p from public.profils where id = uid;
  if p.id is null then return 'Profil introuvable'; end if;
  select valeur into site from prive.reglages where cle = 'site';
  lien := case when site is not null then rtrim(site, '/') || '/#utilisateurs' end;

  return prive.envoyer_aux_admins(
    'Nouvelle demande d''accès : ' || coalesce(nullif(p.nom, ''), p.email),
    '<div style="font-family:Arial,sans-serif;font-size:15px;color:#151a33">'
    || '<h2 style="color:#22306b;font-weight:normal">Nouvelle demande d''accès à l''inventaire</h2>'
    || '<table cellpadding="6" style="border-collapse:collapse">'
    || '<tr><td style="color:#5b6180">Nom</td><td><b>' || prive.html(p.nom) || '</b></td></tr>'
    || '<tr><td style="color:#5b6180">Adresse mail</td><td>' || prive.html(p.email) || '</td></tr>'
    || '<tr><td style="color:#5b6180">Organisme</td><td>' || prive.html(p.organisation) || '</td></tr>'
    || '<tr><td style="color:#5b6180">Adresse postale</td><td>' || replace(prive.html(p.adresse), E'\n', '<br>') || '</td></tr>'
    || '<tr><td style="color:#5b6180">N° de mobile et/ou de fixe</td><td>' || prive.html(p.tel) || '</td></tr>'
    || '<tr><td style="color:#5b6180">Anonyme</td><td>' || case when p.anonyme then 'oui' else 'non' end || '</td></tr>'
    || '<tr><td style="color:#5b6180">Motif</td><td>' || replace(prive.html(p.motif), E'\n', '<br>') || '</td></tr>'
    || '</table>'
    || case when lien is not null
         then '<p style="margin-top:20px"><a href="' || prive.html(lien) || '" style="background:#c8391f;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none">Examiner la demande</a></p>'
         else '<p>Connectez-vous à l''inventaire, onglet Utilisateurs, pour accepter ou refuser la demande.</p>' end
    || '</div>');
end $$;
revoke all on function prive.notifier_nouvelle_demande(uuid) from public, anon, authenticated;

-- 3. Déclenchement : quand l'adresse mail du nouvel utilisateur est confirmée
--    (ou dès l'inscription si la confirmation par e-mail est désactivée).
create or replace function prive.sur_confirmation() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.email_confirmed_at is not null
     and (tg_op = 'INSERT' or old.email_confirmed_at is null) then
    begin
      perform prive.notifier_nouvelle_demande(new.id);
    exception when others then
      raise warning 'Notification administrateurs non envoyée : %', sqlerrm;  -- n'empêche jamais l'inscription
    end;
  end if;
  return new;
end $$;

drop trigger if exists notifier_admins on auth.users;
drop trigger if exists zz_notifier_admins on auth.users;
-- Nom en "zz_" : PostgreSQL exécute les déclencheurs par ordre alphabétique,
-- celui-ci passe donc après la création du profil (on_auth_user_created).
create trigger zz_notifier_admins after insert or update of email_confirmed_at on auth.users
  for each row execute function prive.sur_confirmation();

-- 4. Nouvelle fiche créée ------------------------------------------------
create or replace function prive.liste(j jsonb, autre text) returns text
language sql immutable as $$
  select nullif(string_agg(case when x = 'autre' and coalesce(autre,'') <> '' then autre else x end, ', '), '')
  from jsonb_array_elements_text(case when jsonb_typeof(j) = 'array' then j else '[]'::jsonb end) x
$$;

create or replace function prive.notifier_nouvelle_fiche(fid uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
  o     public.oeuvres;
  d     jsonb;
  aut   public.profils;
  site  text;
  titre text;
  tech  text;
  dims  text;
  ligne text := '';
begin
  if (select valeur from prive.reglages where cle = 'alerte_fiches') = 'non' then return 'Alertes fiches désactivées'; end if;
  select * into o from public.oeuvres where id = fid;
  if o.id is null then return 'Fiche introuvable'; end if;
  d := o.data;
  select * into aut from public.profils where id = o.modifie_par;
  select valeur into site from prive.reglages where cle = 'site';
  titre := coalesce(nullif(trim(d->>'titre'), ''), 'Sans titre');
  tech  := concat_ws(' sur ', prive.liste(d->'technique', d->>'techniqueAutre'), prive.liste(d->'support', d->>'supportAutre'));
  dims  := case when coalesce(d->>'dimSansH','') <> '' or coalesce(d->>'dimSansL','') <> ''
                then coalesce(nullif(d->>'dimSansH',''),'?') || ' × ' || coalesce(nullif(d->>'dimSansL',''),'?') || ' cm' end;

  ligne := ligne || '<tr><td style="color:#5b6180">Créée par</td><td>' || prive.html(coalesce(nullif(aut.nom,''), aut.email, 'inconnu')) || '</td></tr>';
  if prive.liste(d->'sujets', d->>'sujetAutre') is not null then
    ligne := ligne || '<tr><td style="color:#5b6180">Sujet</td><td>' || prive.html(prive.liste(d->'sujets', d->>'sujetAutre')) || '</td></tr>'; end if;
  if d->>'dateExec' = 'oui' and coalesce(d->>'date','') <> '' then
    ligne := ligne || '<tr><td style="color:#5b6180">Date</td><td>' || prive.html(d->>'date') || '</td></tr>'; end if;
  if tech <> '' then
    ligne := ligne || '<tr><td style="color:#5b6180">Technique</td><td>' || prive.html(tech) || '</td></tr>'; end if;
  if dims is not null then
    ligne := ligne || '<tr><td style="color:#5b6180">Dimensions</td><td>' || prive.html(dims) || ' (sans cadre)</td></tr>'; end if;
  if coalesce(d->>'propNom','') <> '' or coalesce(d->>'propRaison','') <> '' then
    ligne := ligne || '<tr><td style="color:#5b6180">Propriétaire</td><td>' || prive.html(concat_ws(' — ', nullif(d->>'propNom',''), nullif(d->>'propRaison',''))) || '</td></tr>'; end if;
  ligne := ligne || '<tr><td style="color:#5b6180">Photos</td><td>' || coalesce(jsonb_array_length(case when jsonb_typeof(d->'photos') = 'array' then d->'photos' end), 0) || '</td></tr>';

  return prive.envoyer_aux_admins(
    'Nouvelle fiche : ' || titre,
    '<div style="font-family:Arial,sans-serif;font-size:15px;color:#151a33">'
    || '<h2 style="color:#22306b;font-weight:normal">Nouvelle fiche : ' || prive.html(titre) || '</h2>'
    || '<table cellpadding="6" style="border-collapse:collapse">' || ligne || '</table>'
    || case when site is not null
         then '<p style="margin-top:20px"><a href="' || prive.html(rtrim(site, '/') || '/#f-' || o.id) || '" style="background:#c8391f;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none">Ouvrir la fiche</a></p>'
         else '' end
    || '</div>',
    o.modifie_par);   -- l'auteur de la fiche n'est pas prévenu de sa propre saisie
end $$;
revoke all on function prive.notifier_nouvelle_fiche(uuid) from public, anon, authenticated;

create or replace function prive.sur_nouvelle_fiche() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  begin
    perform prive.notifier_nouvelle_fiche(new.id);
  exception when others then
    raise warning 'Notification nouvelle fiche non envoyée : %', sqlerrm;  -- n'empêche jamais l'enregistrement
  end;
  return new;
end $$;

drop trigger if exists zz_notifier_nouvelle_fiche on public.oeuvres;
create trigger zz_notifier_nouvelle_fiche after insert on public.oeuvres
  for each row execute function prive.sur_nouvelle_fiche();

-- =====================================================================
--  RÉGLAGES — remplacez les trois valeurs ci-dessous, puis exécutez
--  ces trois lignes (sélectionnez-les et cliquez sur Run) :
--
--  select prive.definir_cle_brevo('xkeysib-VOTRE-CLE-API-BREVO');
--  insert into prive.reglages values ('expediteur', 'adresse.confirmee@dans-brevo.be') on conflict (cle) do update set valeur = excluded.valeur;
--  insert into prive.reglages values ('site', 'https://adriennejouclard.netlify.app') on conflict (cle) do update set valeur = excluded.valeur;
--
--  TEST — envoie aux administrateurs un exemple basé sur votre propre profil :
--
--  select prive.notifier_nouvelle_demande((select id from public.profils where role = 'admin' limit 1));
--
--  TEST nouvelle fiche — sur la fiche la plus récente (vous êtes exclue
--  si vous en êtes l'autrice ; le message l'indiquera alors) :
--
--  select prive.notifier_nouvelle_fiche((select id from public.oeuvres order by cree_le desc limit 1));
--
--  Pour couper les alertes de nouvelles fiches (et 'oui' pour les rétablir) :
--
--  insert into prive.reglages values ('alerte_fiches', 'non') on conflict (cle) do update set valeur = excluded.valeur;
--
--  RÉSULTAT DE L'ENVOI (quelques secondes après le test) :
--
--  select status_code, content from net._http_response order by created desc limit 3;
--  -> 201 = e-mail accepté par Brevo.
-- =====================================================================
