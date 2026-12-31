import 'package:flutter/material.dart';

import '../../demo/demo_config.dart';

class LegalScreens {
  static Widget privacyPolicy() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Privacy Policy',
            style: Theme.of(_context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          if (kDemoMode)
            _buildSection(
              'This Demo',
              'The demo has no accounts server. What you enter stays in this browser, except for the AI and map requests described under "Services We Use".',
            ),
          _buildSection(
            'Introduction',
            'Moodiary is a student project for tracking your mood and writing a journal. This page explains what we keep, who else handles it, and how to delete it.',
          ),
          _buildSection(
            'What We Keep',
            '• Account: name, email address and a scrambled (hashed) password. If you use Google to sign in, we get your name, email address, profile picture link and Google account ID instead of a password\n'
                '• Profile: bio, photo and personality test results\n'
                '• Moods and journal: your entries and activities\n'
                '• Messages: chats with friends and with your AI companion\n'
                '• Community: forum posts, comments, likes and reports\n'
                '• Notifications: past notifications and, on phones, a token that lets us send them',
          ),
          _buildSection(
            'What Other People Can See',
            'Your email address and journal are never shown to other users. People can find you in suggestions, by name, or by typing your full email address. They can see your name, photo and bio. Friends can also see your latest mood. Forum posts and comments show your name unless you post anonymously. If you make your profile public, anyone can see your latest mood, streak, personality type, partner and forum posts that are not anonymous.',
          ),
          _buildSection(
            'Services We Use',
            '• Groq creates the AI replies, insights and suggestions. It receives your messages to the AI companion, your recent moods and activities, and short parts of recent journal entries. We do not send your name or email address, but please leave out details you do not want to share.\n'
                '• OpenStreetMap services show the map and find nearby clinics. They receive the location you search. We do not save your location.\n'
                '• MongoDB Atlas stores the data and Railway runs the server.\n'
                '• Mailgun sends account emails and weekly reports.\n'
                '• Google handles sign-in if you choose it. We cannot see your Google password or anything else in your Google account.\n'
                '• Google Firebase delivers phone notifications, which can include message text.\n'
                'We do not sell your data or show ads.',
          ),
          _buildSection(
            'Deleting Your Data',
            'You can delete your account in Settings, under Account management. This removes your profile, moods, journal, posts, comments and chats, including the chats your friends see. We keep reports other people made about your account, for safety.',
          ),
          _buildSection(
            'Security',
            'Data is encrypted while it travels between the app and our server. Journals and chats are not end-to-end encrypted, so whoever runs Moodiary could technically read them. No service can promise perfect security.',
          ),
          _buildSection(
            'Contact Us',
            'If you have any questions about this Privacy Policy, please contact us at: jestergatchalian@gmail.com',
          ),
        ],
      ),
    );
  }

  static Widget termsOfService() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Terms of Service',
            style: Theme.of(_context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          _buildSection(
            'Introduction',
            'Welcome to Moodiary. These Terms of Service ("Terms") are a binding agreement between you and Moodiary regarding your use of our mobile application and services.',
          ),
          _buildSection(
            'Acceptance of Terms',
            'By accessing and using Moodiary, you accept and agree to be bound by the terms and provision of this agreement. If you do not agree to abide by the above, please do not use this service.',
          ),
          _buildSection(
            'Use License',
            'Permission is granted to temporarily download one copy of the materials (information or software) on Moodiary\'s mobile application for personal, non-commercial transitory viewing only.',
          ),
          _buildSection(
            'User Responsibilities',
            'You are responsible for:\n'
                '• Maintaining the confidentiality of your account information\n'
                '• All activities that occur under your account\n'
                '• Compliance with all laws and regulations\n'
                '• Not posting harmful, abusive, or illegal content\n'
                '• Respecting other users\' privacy and rights',
          ),
          _buildSection(
            'Content Guidelines',
            'You may not post content that:\n'
                '• Is hateful, harassing, or discriminatory\n'
                '• Violates intellectual property rights\n'
                '• Is explicit or inappropriate\n'
                '• Promotes illegal activities\n'
                '• Contains malware or harmful code',
          ),
          _buildSection(
            'Disclaimers',
            'The materials on Moodiary\'s application are provided on an \'as is\' basis. Moodiary makes no warranties, expressed or implied, and hereby disclaims and negates all other warranties including, without limitation, implied warranties or conditions of merchantability, fitness for a particular purpose, or non-infringement of intellectual property or other violation of rights.',
          ),
          _buildSection(
            'Limitations',
            'In no event shall Moodiary or its suppliers be liable for any damages (including, without limitation, damages for loss of data or profit, or due to business interruption) arising out of the use or inability to use the materials on Moodiary\'s application.',
          ),
          _buildSection(
            'Modifications',
            'Moodiary may revise these Terms of Service at any time without notice. By using this application, you are agreeing to be bound by the then current version of these Terms of Service.',
          ),
          _buildSection(
            'Contact Us',
            'If you have any questions about these Terms of Service, please contact us at: jestergatchalian@gmail.com',
          ),
        ],
      ),
    );
  }

  static Widget _buildSection(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(
            _context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(content, style: Theme.of(_context).textTheme.bodyMedium),
        const SizedBox(height: 16),
      ],
    );
  }

  static late BuildContext _context;
}

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    LegalScreens._context = context;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy Policy'),
        elevation: 0,
        backgroundColor: Theme.of(context).colorScheme.primary,
      ),
      body: LegalScreens.privacyPolicy(),
    );
  }
}

class TermsOfServiceScreen extends StatelessWidget {
  const TermsOfServiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    LegalScreens._context = context;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Terms of Service'),
        elevation: 0,
        backgroundColor: Theme.of(context).colorScheme.primary,
      ),
      body: LegalScreens.termsOfService(),
    );
  }
}
