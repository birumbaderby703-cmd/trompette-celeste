# Sauvegarde et restauration
- Automatique : workflow `.github/workflows/backup.yml` (hebdomadaire, dépôt PRIVÉ obligatoire, secret `SUPABASE_DB_URL`).
- Manuelle : `pg_dump "$SUPABASE_DB_URL" --no-owner --no-privileges -Fc -f backup.dump`
- Restauration (sur un projet de test d'abord) : `pg_restore --clean --if-exists --no-owner -d "$URL_CIBLE" backup.dump`
- Fichiers (Storage) : à exporter régulièrement depuis le tableau de bord Supabase.
- Testez une restauration complète avant le lancement officiel.
