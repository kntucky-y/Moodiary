part of 'user_profile_screen.dart';

class _ProfileLaptop extends StatelessWidget {
  const _ProfileLaptop({required this.page});

  final _UserProfileScreenState page;

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: page._profileFuture,
    builder: (context, snapshot) {
      final bundle = snapshot.data;
      final profile = bundle?['profile'] as Map<String, dynamic>?;
      final user = profile?['user'] as Map<String, dynamic>?;
      if (user == null) {
        final loading = snapshot.connectionState == ConnectionState.waiting;
        return LaptopPage(
          title: 'Profile',
          children: [
            if (loading)
              const LoadingShapes()
            else
              LoadFailed(what: 'your profile', onRetry: page._loadProfile),
          ],
        );
      }
      page._fillFrom(user);
      final partner = profile?['partner'] as Map<String, dynamic>?;
      return LaptopPage(
        title: 'Profile',
        actions: [
          if (page._isEditing) ...[
            IconButton(
              onPressed: page._cancelEditing,
              tooltip: 'Cancel',
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
            LaptopButton(
              label: LaptopScope.of(context) ? 'Save changes' : 'Save',
              icon: Icons.check_rounded,
              primary: true,
              onPressed: page._saveProfile,
            ),
          ] else
            IconButton(
              onPressed: page._startEditing,
              tooltip: 'Edit profile',
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
        ],
        children: [
          _AboutCard(page: page, user: user),
          SizedBox(height: LaptopScope.of(context) ? 24 : 16),
          LaptopColumns(
            left: [
              _TodayCard(page: page),
              if (partner != null) _PartnerCard(page: page, partner: partner),
              _MbtiCard(
                page: page,
                type: user['mbtiLatestType'] as String?,
                history: page._recentMbti(bundle),
              ),
            ],
            right: [
              _PostsCard(posts: page._myPosts(bundle, user)),
              GlassContainer(
                padding: EdgeInsets.zero,
                child: _ProfileActions(page: page),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class _AboutCard extends StatelessWidget {
  const _AboutCard({required this.page, required this.user});

  final _UserProfileScreenState page;
  final Map<String, dynamic> user;

  Widget _field(
    String label,
    TextEditingController controller, {
    TextInputType? keyboard,
    int lines = 1,
    int? maxLength,
  }) => TextField(
    controller: controller,
    keyboardType: keyboard,
    minLines: lines,
    maxLines: lines,
    maxLength: maxLength,
    decoration: InputDecoration(labelText: label, alignLabelWithHint: true),
  );

  @override
  Widget build(BuildContext context) {
    final image = page._cachedAvatarImage(
      page._selectedAvatarDataUrl ?? page._currentAvatarUrl,
    );
    final name = '${user['name'] ?? ''}';
    final bio = '${user['bio'] ?? ''}'.trim();
    final since = DateTime.tryParse('${user['createdAt']}');
    final laptop = LaptopScope.of(context);
    final nameField = _field('Name', page._nameController);
    final email = _field(
      'Email',
      page._emailController,
      keyboard: TextInputType.emailAddress,
    );
    final stacked = !laptop && page._isEditing;
    return LaptopCard(
      child: Flex(
        direction: stacked ? Axis.vertical : Axis.horizontal,
        mainAxisSize: stacked ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: stacked
            ? CrossAxisAlignment.stretch
            : CrossAxisAlignment.start,
        spacing: laptop ? 24 : 16,
        children: [
          Column(
            spacing: 8,
            children: [
              ExcludeSemantics(
                child: CircleAvatar(
                  radius: laptop ? 48 : 36,
                  backgroundColor: context.mdSelected,
                  backgroundImage: image,
                  child: image == null
                      ? Text(
                          name.isEmpty
                              ? '?'
                              : name.characters.first.toUpperCase(),
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w600,
                            color: context.mdPrimaryText,
                          ),
                        )
                      : null,
                ),
              ),
              if (page._isEditing)
                LaptopButton(
                  label: 'Change picture',
                  icon: Icons.photo_camera_outlined,
                  onPressed: page._pickAvatarImage,
                ),
            ],
          ),
          Flexible(
            flex: stacked ? 0 : 1,
            fit: stacked ? FlexFit.loose : FlexFit.tight,
            child: page._isEditing
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      if (laptop)
                        Row(
                          spacing: 16,
                          children: [
                            Expanded(child: nameField),
                            Expanded(child: email),
                          ],
                        )
                      else ...[
                        nameField,
                        email,
                      ],
                      _field(
                        'Bio',
                        page._bioController,
                        keyboard: TextInputType.multiline,
                        lines: 4,
                        maxLength: 500,
                      ),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(
                          fontSize: 20,
                          height: 1.5,
                          fontWeight: FontWeight.w600,
                          color: context.mdPrimaryText,
                        ),
                      ),
                      Text(
                        '${user['email'] ?? ''}',
                        style: laptopMuted(context),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        bio.isEmpty ? 'No bio yet.' : bio,
                        style: bio.isEmpty
                            ? laptopMuted(context)
                            : TextStyle(
                                fontSize: 14,
                                height: 1.5,
                                color: context.mdPrimaryText,
                              ),
                      ),
                      if (since != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Member since ${MaterialLocalizations.of(context).formatMonthYear(since.toLocal())}',
                          style: laptopMuted(context),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.page});

  final _UserProfileScreenState page;

  @override
  Widget build(BuildContext context) {
    final logged = page._currentMoodLabel != 'No mood logged';
    final days = page._streakCount;
    return LaptopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Row(
            children: [
              const Expanded(child: LaptopHeading('Today')),
              // Phones have both in the bar.
              if (LaptopScope.of(context)) ...[
                IconButton(
                  onPressed: () =>
                      LaptopNav.instance.open(MoodiaryTab.calendar),
                  tooltip: 'Open Calendar',
                  icon: const Icon(Icons.calendar_month_outlined, size: 20),
                ),
                IconButton(
                  onPressed: () => LaptopNav.instance.open(MoodiaryTab.journal),
                  tooltip: 'Open Journal',
                  icon: const Icon(Icons.book_outlined, size: 20),
                ),
              ],
            ],
          ),
          Row(
            spacing: 16,
            children: [
              if (logged)
                Drawing(asset: page._currentMoodAsset, size: 56)
              else
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: context.mdLine, width: 1.5),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(page._currentMoodLabel, style: laptopStrong(context)),
                    Text(
                      'Score ${page._todayMoodScore}',
                      style: laptopMuted(context),
                    ),
                  ],
                ),
              ),
              StreakFlame(lit: page._streakLit, size: 24),
              Text(
                '$days ${days == 1 ? 'day' : 'days'}',
                semanticsLabel: streakLabel(days),
                style: laptopStrong(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PartnerCard extends StatelessWidget {
  const _PartnerCard({required this.page, required this.partner});

  final _UserProfileScreenState page;
  final Map<String, dynamic> partner;

  @override
  Widget build(BuildContext context) {
    final name = partner['name'] as String? ?? 'Partner';
    return GlassContainer(
      padding: EdgeInsets.zero,
      child: ListTile(
        contentPadding: EdgeInsets.symmetric(
          horizontal: LaptopScope.of(context) ? 24 : 16,
          vertical: 8,
        ),
        leading: BuddyAvatar(
          name: name,
          image: page._cachedAvatarImage(partner['avatarUrl'] as String?),
        ),
        title: Text(name, style: laptopStrong(context)),
        subtitle: Text('Partner', style: laptopMuted(context)),
        trailing: const Icon(Icons.chevron_right_rounded, size: 20),
        onTap: () => page._showPartner(partner),
      ),
    );
  }
}

class _MbtiCard extends StatelessWidget {
  const _MbtiCard({
    required this.page,
    required this.type,
    required this.history,
  });

  final _UserProfileScreenState page;
  final String? type;
  final List<Map<String, dynamic>> history;

  @override
  Widget build(BuildContext context) => LaptopCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: LaptopHeading('MBTI personality')),
            if (type == null)
              LaptopButton(
                label: 'Take the test',
                onPressed: page._takeMbtiTest,
              )
            else
              IconButton(
                onPressed: page._takeMbtiTest,
                tooltip: 'Retake the test',
                icon: const Icon(Icons.replay_rounded, size: 20),
              ),
          ],
        ),
        Text(
          type ?? 'No result yet.',
          style: type == null
              ? laptopMuted(context)
              : laptopStrong(context).copyWith(fontSize: 20),
        ),
        for (final entry in history)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${entry['mbtiType'] ?? 'N/A'}',
                    style: laptopMuted(context),
                  ),
                ),
                Text(switch (DateTime.tryParse('${entry['createdAt']}')) {
                  final date? => MaterialLocalizations.of(
                    context,
                  ).formatShortDate(date.toLocal()),
                  null => '',
                }, style: laptopMuted(context)),
              ],
            ),
          ),
      ],
    ),
  );
}

class _PostsCard extends StatelessWidget {
  const _PostsCard({required this.posts});

  final List<Map<String, dynamic>> posts;

  @override
  Widget build(BuildContext context) => LaptopCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const LaptopHeading('Your forum posts'),
        if (posts.isEmpty)
          Text('No forum posts yet.', style: laptopMuted(context)),
        for (final post in posts)
          Semantics(
            button: true,
            child: InkWell(
              onTap: () =>
                  LaptopNav.instance.openPost('${post['id'] ?? post['_id']}'),
              borderRadius: BorderRadius.circular(context.mdRadiusSm),
              focusColor: Colors.transparent,
              child: FocusRing(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        post['title'] as String? ?? 'Untitled post',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: laptopStrong(context),
                      ),
                      Text(
                        post['content'] as String? ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: laptopMuted(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
