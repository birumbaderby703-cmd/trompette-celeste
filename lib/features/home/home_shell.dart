import 'package:flutter/material.dart';
import '../../core/app_session.dart';
import '../../core/labels.dart';
import '../../core/ui.dart';
import '../admin/admin_screen.dart';
import '../archives/archives_screen.dart';
import '../attendance/attendance_screen.dart';
import '../comms/announcements_screen.dart';
import '../comms/notifications_screen.dart';
import '../dashboard/dashboard_screen.dart';
import '../events/events_screen.dart';
import '../finance/finance_screen.dart';
import '../members/members_screen.dart';
import '../members/profile_screen.dart';
import '../music/music_screen.dart';
import '../spiritual/spiritual_screen.dart';

class _Item {
  final String title;
  final IconData icon;
  final Widget Function() build;
  const _Item(this.title, this.icon, this.build);
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int idx = 0;

  List<_Item> get items {
    final s = AppSession.I;
    return [
      _Item('Accueil', Icons.dashboard_outlined, () => const DashboardScreen()),
      if (s.isStaff) _Item('Membres', Icons.groups_outlined, () => const MembersScreen()),
      _Item('Présences', Icons.fact_check_outlined, () => const AttendanceScreen()),
      _Item('Finances', Icons.account_balance_wallet_outlined, () => const FinanceScreen()),
      _Item('Chants', Icons.library_music_outlined, () => const MusicScreen()),
      _Item('Calendrier', Icons.event_outlined, () => const EventsScreen()),
      _Item('Annonces', Icons.campaign_outlined, () => const AnnouncementsScreen()),
      _Item('Archives', Icons.photo_library_outlined, () => const ArchivesScreen()),
      _Item('Vie spirituelle', Icons.menu_book_outlined, () => const SpiritualScreen()),
      _Item('Notifications', Icons.notifications_outlined, () => const NotificationsScreen()),
      _Item('Mon profil', Icons.person_outline, () => const ProfileScreen()),
      if (s.isAdmin) _Item('Administration', Icons.admin_panel_settings_outlined, () => const AdminScreen()),
    ];
  }

  Widget _menu(bool wide) {
    final list = items;
    final p = AppSession.I.profile!;
    return ListView(children: [
      DrawerHeader(
        decoration: const BoxDecoration(color: Color(0xFF0B2A5B)),
        child: Row(children: [
          Avatar(path: p['photo_path'], name: fullName(p), radius: 28),
          const SizedBox(width: 12),
          Expanded(
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(fullName(p), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            Text(roleLabels[p['role']] ?? '', style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ])),
        ]),
      ),
      for (var i = 0; i < list.length; i++)
        ListTile(
          leading: Icon(list[i].icon),
          title: Text(list[i].title),
          selected: i == idx,
          onTap: () {
            setState(() => idx = i);
            if (!wide) Navigator.pop(context);
          },
        ),
      const Divider(),
      ListTile(
        leading: const Icon(Icons.brightness_6_outlined),
        title: const Text('Mode clair / sombre'),
        onTap: () => themeMode.value = Theme.of(context).brightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark,
      ),
      ListTile(leading: const Icon(Icons.logout), title: const Text('Déconnexion'), onTap: () => sb.auth.signOut()),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final list = items;
    if (idx >= list.length) idx = 0;
    final wide = MediaQuery.of(context).size.width >= 900;
    final body = KeyedSubtree(key: ValueKey(list[idx].title), child: list[idx].build());
    return Scaffold(
      appBar: AppBar(title: Text(list[idx].title)),
      drawer: wide ? null : Drawer(child: _menu(false)),
      body: wide
          ? Row(children: [SizedBox(width: 270, child: Material(child: _menu(true))), const VerticalDivider(width: 1), Expanded(child: body)])
          : body,
    );
  }
}
