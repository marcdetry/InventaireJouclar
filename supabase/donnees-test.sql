-- =====================================================================
--  Données FICTIVES pour la base de test locale (Supabase sur votre ordinateur).
--  Chargé automatiquement par « supabase start » (premier démarrage)
--  et par « supabase db reset » (remise à zéro).
--  NE JAMAIS lancer ce script dans la vraie base Supabase en ligne.
--
--  Comptes de test (mot de passe pour tous : motdepasse) :
--    admin@test.local    → administratrice
--    saisie@test.local   → saisie et modification
--    lecture@test.local  → consultation seule
--    attente@test.local  → demande en attente de validation
-- =====================================================================

do $$
declare
  u record;
begin
  for u in select * from (values
    ('11111111-1111-1111-1111-111111111111'::uuid, 'admin@test.local',   'Admin Test',   'admin',   'actif'),
    ('22222222-2222-2222-2222-222222222222'::uuid, 'saisie@test.local',  'Saisie Test',  'saisie',  'actif'),
    ('33333333-3333-3333-3333-333333333333'::uuid, 'lecture@test.local', 'Lecture Test', 'lecture', 'actif'),
    ('44444444-4444-4444-4444-444444444444'::uuid, 'attente@test.local', 'Personne En Attente', null, 'en_attente')
  ) as t(id, email, nom, role, statut)
  loop
    insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                            raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                            confirmation_token, recovery_token, email_change_token_new, email_change,
                            email_change_token_current, reauthentication_token)
    values ('00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
            extensions.crypt('motdepasse', extensions.gen_salt('bf')), now(),
            '{"provider":"email","providers":["email"]}',
            jsonb_build_object('nom', u.nom, 'organisation', 'Compte de test', 'adresse', E'12 rue des Essais\n75000 Paris', 'motif', 'Tests'),
            now(), now(), '', '', '', '', '', '')
    on conflict (id) do nothing;

    insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
    values (gen_random_uuid(), u.id, u.id::text,
            jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
            'email', now(), now(), now())
    on conflict do nothing;

    -- Le profil est créé automatiquement (statut « en attente ») : on lui donne ses droits.
    update public.profils set role = u.role, statut = u.statut,
           anonyme = (u.email = 'lecture@test.local'),
           valide_le = case when u.statut = 'actif' then now() end
     where id = u.id;
  end loop;
end $$;

-- Quelques fiches d'œuvres fictives
insert into public.oeuvres (id, cree_par, data) values
('aaaaaaa1-0000-0000-0000-000000000001', '11111111-1111-1111-1111-111111111111', jsonb_build_object(
  'titre','TEST — Moisson en Beauce','sujets',jsonb_build_array('Travaux des champs'),
  'dateExec','oui','date','1925','technique',jsonb_build_array('huile'),'support',jsonb_build_array('toile'),
  'dimSansH','54','dimSansL','65','propNom','Collection fictive A','statut','À jour',
  'creeLe','2026-01-10','creePar','Admin Test','photos','[]'::jsonb,'expos','[]'::jsonb)),
('aaaaaaa1-0000-0000-0000-000000000002', '11111111-1111-1111-1111-111111111111', jsonb_build_object(
  'titre','TEST — Le cirque','sujets',jsonb_build_array('Cirque'),
  'dateExec','non','technique',jsonb_build_array('gouache'),'support',jsonb_build_array('carton'),
  'dimSansH','30','dimSansL','40','propRaison','Musée fictif','statut','À mettre à jour',
  'creeLe','2026-02-03','creePar','Admin Test','photos','[]'::jsonb,'expos','[]'::jsonb)),
('aaaaaaa1-0000-0000-0000-000000000003', '22222222-2222-2222-2222-222222222222', jsonb_build_object(
  'titre','TEST — Portrait de femme','sujets',jsonb_build_array('Portrait'),
  'dateExec','oui','date','1931','technique',jsonb_build_array('pastel'),'support',jsonb_build_array('papier'),
  'dimSansH','45','dimSansL','36','propNom','Collection fictive B','statut','À mettre à jour',
  'creeLe','2026-03-15','creePar','Saisie Test','photos','[]'::jsonb,'expos','[]'::jsonb)),
('aaaaaaa1-0000-0000-0000-000000000004', '22222222-2222-2222-2222-222222222222', jsonb_build_object(
  'titre','TEST — Village sous la neige','sujets',jsonb_build_array('Scène en hiver','Scène rurale'),
  'dateExec','oui','date','1928','technique',jsonb_build_array('huile'),'support',jsonb_build_array('bois'),
  'dimSansH','38','dimSansL','46','propNom','Collection fictive A','statut','À jour',
  'creeLe','2026-04-02','creePar','Saisie Test','photos','[]'::jsonb,'expos','[]'::jsonb))
on conflict (id) do nothing;
