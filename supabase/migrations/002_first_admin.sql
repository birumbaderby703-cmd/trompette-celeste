-- À exécuter UNE SEULE FOIS, après avoir créé votre compte dans l'application.
update profiles set role = 'admin', is_treasurer = true, status = 'active'
where email = 'VOTRE_EMAIL@exemple.com';
