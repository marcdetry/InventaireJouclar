# Inventaire des œuvres d'Adrienne Jouclard

Application web d'inventaire (fiches d'identification des œuvres, photos, comptes utilisateurs).

- Site en ligne : https://adriennejouclard.netlify.app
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
| `supabase/config.jsonc` | Réglages de la base de test locale |
| `supabase/donnees-test.sql` | Comptes et fiches fictifs pour la base de test locale |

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

## Tester sur son ordinateur (base de test locale)

Prérequis (une seule fois, sur Mac) : Docker Desktop et la commande `supabase`
(`brew install supabase/tap/supabase`).

1. Démarrer Docker Desktop.
2. Dans le Terminal, se placer dans ce dossier puis lancer `supabase start`
   (la première fois, le téléchargement prend plusieurs minutes).
   La base est créée avec `supabase/schema.sql`, `supabase/notifications.sql`
   et les données fictives de `supabase/donnees-test.sql`.
3. Dans un second onglet du Terminal, toujours dans ce dossier :
   `python3 -m http.server 3000 --directory app`
4. Ouvrir http://127.0.0.1:3000 : un bandeau jaune « VERSION DE TEST » s'affiche.
   Comptes : `admin@test.local`, `saisie@test.local`, `lecture@test.local`,
   `attente@test.local` — mot de passe `motdepasse`.

Utile :
- Tableau de bord local (tables, photos, SQL) : http://127.0.0.1:54323
- E-mails envoyés par la base locale (confirmation, mot de passe oublié) : http://127.0.0.1:54324
- Remettre les données de test à zéro : `supabase db reset`
- Arrêter : `supabase stop` (et Ctrl+C dans l'onglet du serveur web)

`config.js` choisit tout seul la base : locale sur 127.0.0.1 / localhost, en ligne ailleurs.
Les alertes Brevo ne partent pas en local (pas de clé), c'est normal.
