# TROMPETTE CÉLESTE APP — Projet complet

Application Flutter (Android + Web) avec Supabase. Aucun service payant requis.

## Étape 1 — Supabase (base de données)
1. Créez un projet gratuit sur https://supabase.com
2. SQL Editor : exécutez dans l'ordre `001_schema.sql`, `003_functions_triggers.sql`, `004a_pending_status.sql` (seul), puis `004b_approval_and_code.sql` (changez le code d'inscription dedans)
3. Authentication > Providers > Email : activez « Confirm email »
4. Authentication > URL Configuration : mettez l'adresse de votre version web comme « Site URL » (pour la réinitialisation du mot de passe)
5. Database > Extensions : activez `pg_cron`, puis exécutez dans le SQL Editor :
   `select cron.schedule('event-reminders','*/30 * * * *','select public.send_event_reminders()');`
6. Settings > API : copiez « Project URL » et « anon public key » (JAMAIS la service_role)

## Étape 2 — Compiler l'APK sans ordinateur puissant (GitHub gratuit)
1. Créez un compte GitHub et un dépôt **privé**, puis envoyez-y tout ce dossier
2. Dépôt > Settings > Secrets and variables > Actions > New repository secret :
   - `SUPABASE_URL` = Project URL
   - `SUPABASE_ANON_KEY` = anon public key
   - `SUPABASE_DB_URL` = chaîne de connexion Postgres (pour les sauvegardes)
3. Onglet Actions > « Build APK et Web » > Run workflow
4. Après quelques minutes : téléchargez l'artefact `trompette-celeste-apk` (fichier app-release.apk) et installez-le sur Android
5. L'artefact `trompette-celeste-web` contient la version Web (à publier sur Netlify, Cloudflare Pages ou GitHub Pages, gratuits)

## Étape 3 — Premier administrateur
Créez votre compte dans l'application, confirmez l'e-mail, puis exécutez `002_first_admin.sql` (avec votre e-mail).
Ensuite, depuis l'app : Membres > fiche d'un membre pour attribuer rôles, pupitres, départements, statut trésorier.

## Logo
Placez votre logo dans `assets/images/logo.png` avant de compiler.

## Tests de sécurité
Voir `supabase/tests/security_tests.sql` (à exécuter avant le lancement) et `flutter test`.

## Limites connues (honnêtes)
- Notifications : elles sont enregistrées dans l'application (liste + préférences + rappels 24h). Les notifications push système (Firebase Cloud Messaging) ne sont PAS câblées : elles demandent votre propre projet Firebase et un fichier google-services.json.
- Authentification renforcée (2FA) des administrateurs : à activer dans Supabase (Authentication > MFA) ; non implémentée dans l'interface.
- Création directe d'un membre par la direction : impossible sans clé secrète côté serveur ; chaque choriste crée son compte, puis la direction complète sa fiche.
- Réinitialisation de mot de passe : utilisez la version Web (le lien e-mail s'ouvre dans le navigateur).
- Mode hors ligne : les erreurs réseau sont affichées avec un bouton Réessayer ; il n'y a pas de synchronisation hors ligne.
- Le code n'a pas pu être compilé ni testé dans l'environnement de rédaction : la première compilation GitHub peut révéler des erreurs à corriger (envoyez-moi le journal).
