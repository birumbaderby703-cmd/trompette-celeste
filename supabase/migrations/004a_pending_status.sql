-- À exécuter SEUL, en premier (PostgreSQL exige que cette ligne soit validée avant d'être utilisée).
alter type member_status add value if not exists 'pending';
