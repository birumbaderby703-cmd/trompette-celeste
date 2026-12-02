import 'package:intl/intl.dart';

const roleLabels = {
  'admin': 'Administrateur général',
  'direction': 'Direction',
  'dept_head': 'Responsable de département',
  'choriste': 'Choriste'
};
const voiceLabels = {'soprano': 'Soprano', 'alto': 'Alto', 'tenor': 'Ténor', 'basse': 'Basse'};
const statusLabels = {'pending': 'En attente', 'active': 'Actif', 'inactive': 'Inactif', 'suspended': 'Suspendu'};
const eventKindLabels = {
  'repetition': 'Répétition', 'concert': 'Concert', 'culte': 'Culte', 'reunion': 'Réunion', 'priere': 'Prière',
  'jeune': 'Jeûne', 'sortie': 'Sortie', 'social': 'Activité sociale', 'formation': 'Formation musicale'
};
const eventStatusLabels = {'planned': 'Prévu', 'confirmed': 'Confirmé', 'cancelled': 'Annulé', 'done': 'Terminé'};
const attLabels = {'present': 'Présent', 'late': 'Retard', 'absent': 'Absent', 'excused': 'Excusé'};
const txCatLabels = {
  'monthly_due': 'Cotisation mensuelle', 'concert_contribution': 'Contribution concert',
  'exceptional_contribution': 'Contribution exceptionnelle', 'penalty': 'Pénalité (discipline)',
  'donation': 'Don', 'expense': 'Dépense', 'other': 'Autre'
};
const incomeCats = ['monthly_due', 'concert_contribution', 'exceptional_contribution', 'penalty', 'donation', 'other'];
const mediaKindLabels = {'photo': 'Photo', 'video': 'Vidéo', 'poster': 'Affiche', 'audio': 'Audio'};
const spiritualLabels = {
  'verse': 'Versets', 'meditation': 'Méditations', 'prayer_program': 'Prières', 'teaching': 'Enseignements', 'resource': 'Ressources'
};

String fullName(Map? p) => p == null ? '—' : '${p['first_name'] ?? ''} ${p['last_name'] ?? ''}'.trim();

String fmtDate(dynamic iso, {bool time = true}) {
  if (iso == null) return '—';
  final d = DateTime.parse(iso.toString()).toLocal();
  return DateFormat(time ? 'dd/MM/yyyy HH:mm' : 'dd/MM/yyyy').format(d);
}

String money(num v, String cur) => '${NumberFormat('#,##0.##').format(v)} ${cur == 'BIF' ? 'FBU' : cur}';

num n(dynamic v) => v is num ? v : (num.tryParse('$v') ?? 0);

List<Map<String, dynamic>> rows(dynamic v) =>
    (v as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
