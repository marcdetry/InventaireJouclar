# Inventaire des œuvres d'Adrienne Jouclard

Application web d'inventaire (fiches d'identification des œuvres, photos, comptes utilisateurs).

- Site en ligne : https://adriennejouclar.netlify.app
- Hébergement : Netlify (site statique)
- Base de données, comptes et photos : Supabase
- E-mails : Brevo (SMTP pour l'authentification, API pour les alertes aux administrateurs)

## Contenu

| Dossier / fichier | Rôle |
|---|---|
| `app/index.html` | L'application |
| `app/config.js` | Adresse du projet Supabase et clé publique (« publishable ») |
| `app/supabase.js` | Bibliothèque Supabase pour le navigateur (supabase-js v2) |
| `supabase/schema.sql` | Tables `profils` et `oeuvres`, bucket `photos`, règles de sécurité (RLS) |
| `supabase/notifications.sql` | E-mails d'alerte aux administrateurs via Brevo |
| `docs/GUIDE-INSTALLATION.html` | Guide d'installation pas à pas |

## Rôles

- **admin** : gère les utilisateurs et peut modifier toutes les fiches
- **saisie** : crée des fiches et modifie uniquement les siennes
- **lecture** : consultation seule

Les nouveaux comptes attendent la validation d'un administrateur.

## Sécurité

La clé présente dans `config.js` est la clé publique de Supabase : elle peut être visible.
La protection des données repose sur les règles de `schema.sql`.
Ne jamais déposer ici la clé `secret` / `service_role` de Supabase, ni la clé API Brevo
(celle-ci est rangée dans le coffre-fort chiffré de Supabase).

## Mise à jour du site

Netlify › le site › onglet **Deploys** › glisser le dossier `app`.
