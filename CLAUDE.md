# Consignes pour Claude

Ce dépôt est la **version de test** de l'inventaire Adrienne Jouclard. Il passe avant le site en ligne (https://adriennejouclard.netlify.app).

- À chaque modification de l'application ou des scripts, mettre à jour les fichiers de ce dépôt et les pousser sur la branche `main`, avec un message de commit en français qui explique le changement.
- Garder aussi à jour les documents du projet Claude « Adrienne Jouclar » (app/index.html, app/config.js, supabase/schema.sql, supabase/notifications.sql, guide). Correspondance : `docs/GUIDE-INSTALLATION.html` ici = `claude/GUIDE-INSTALLATION.html` dans le projet.
- Ne publier sur le site Netlify de production **que si l'utilisatrice le demande explicitement** (par ex. « déploie dans Netlify »), après qu'elle a testé la version en local. Publier uniquement le contenu du dossier `app` (outil deploy-site du connecteur Netlify, lancé depuis une copie de `app`), puis vérifier le site en ligne. Si un script SQL est nécessaire, le lancer dans le vrai Supabase **avant** la publication, avec son accord. Sinon, elle recharge elle-même le dossier `app` sur Netlify.
- Les scripts SQL ne sont pas exécutés automatiquement : indiquer s'il faut en lancer un dans Supabase.
- Ne jamais mettre de secret dans ce dépôt (il est public). La clé API Brevo reste dans le coffre-fort (Vault) de Supabase.
- Répondre en français, avec des explications pas à pas pour une utilisatrice non technicienne.
