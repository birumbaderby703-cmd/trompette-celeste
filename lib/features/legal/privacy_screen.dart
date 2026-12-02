import 'package:flutter/material.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Politique de confidentialité')),
        body: const SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: Text(
            'TROMPETTE CÉLESTE APP — Politique de confidentialité\n\n'
            '1. Données collectées\nNom, prénom, adresse e-mail, téléphone (facultatif), photo de profil (facultative), pupitre, présences, situation financière avec la chorale. Nous ne collectons que ce qui est nécessaire à la gestion de la chorale.\n\n'
            '2. Finalité\nGestion des membres, des répétitions, des cotisations, des chants et de la communication interne de la chorale LA TROMPETTE CÉLESTE (église Les Héritiers avec Jésus-Christ).\n\n'
            '3. Accès\nChaque choriste ne voit que ses propres données personnelles, présences et finances. La direction et les personnes autorisées (trésoriers) accèdent aux données nécessaires à leur fonction. Les accès sont contrôlés côté serveur.\n\n'
            '4. Photos et vidéos\nLes photos et vidéos de membres ne sont publiées dans les archives qu\'avec le consentement des personnes concernées.\n\n'
            '5. Vos droits\nVous pouvez corriger vos informations dans « Mon profil », retirer vos consentements et demander l\'effacement : le bouton « Supprimer mes données personnelles » anonymise votre compte. Les écritures financières sont conservées sous forme anonymisée pour la traçabilité comptable.\n\n'
            '6. Sécurité\nMots de passe hachés côté serveur, communications chiffrées (HTTPS), fichiers privés, journal d\'activité, sauvegardes régulières.\n\n'
            '7. Contact\nContactez la direction de la chorale pour toute question.\n\n'
            '(Texte à faire relire et adapter par la direction de la chorale.)',
          ),
        ),
      );
}
