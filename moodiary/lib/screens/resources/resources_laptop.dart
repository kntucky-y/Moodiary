part of 'resources_screen.dart';

/// Links and guides, then clinics on a map with their details beside it.
class _ResourcesLaptop extends StatelessWidget {
  const _ResourcesLaptop({required this.page});

  final _ResourcesScreenState page;

  @override
  Widget build(BuildContext context) {
    final guides = page._featuredResources;
    return LaptopPage(
      title: LaptopScope.of(context) ? 'Resources' : 'Find support',
      back: true,
      subtitle: 'Guides, links and clinics near you.',
      actions: [
        IconButton(
          onPressed: page._loadingResources ? null : page._refreshAll,
          tooltip: 'Refresh resources',
          icon: const Icon(Icons.refresh_rounded, size: 20),
        ),
      ],
      children: [
        LaptopColumns(
          left: [
            _LinkCard(
              page: page,
              title: 'For your mood',
              subtitle: page._analysisScope == 'week'
                  ? 'Based on your week.'
                  : 'Based on how today is going.',
              empty: 'Choose "Look at my day" on Home to get links here.',
              links: [
                for (final link in page._moodLinks)
                  _Link(
                    title: '${link['title'] ?? ''}',
                    onTap: () => page._launchUrl('${link['url'] ?? ''}'),
                  ),
              ],
            ),
          ],
          right: [
            _LinkCard(
              page: page,
              title: "Today's picks",
              subtitle: 'Three to read, new each day.',
              empty: 'Nothing here yet. Check back after your next check-in.',
              links: [
                for (final resource in page._dailyRandomResources)
                  _Link(
                    title: '${resource['title'] ?? ''}',
                    text: '${resource['description'] ?? ''}',
                    onTap: () => page._launchUrl('${resource['url'] ?? ''}'),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 32),
        const LaptopHeading('Guides'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final category in page._categories)
              ChoiceChip(
                label: Text(category),
                selected: category == page._selectedCategory,
                onSelected: (_) => page._setCategory(category),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (guides.isEmpty && page._loadingResources)
          const LoadingShapes(rows: 2)
        else if (guides.isEmpty)
          Text(
            page._resourcesError != null
                ? 'Guides could not load.'
                : 'No guides in this category yet.',
            style: laptopMuted(context),
          )
        else
          LaptopColumns(
            left: [
              for (final (index, guide) in guides.indexed)
                if (index.isEven) _GuideLaptop(page: page, guide: guide),
            ],
            right: [
              for (final (index, guide) in guides.indexed)
                if (index.isOdd) _GuideLaptop(page: page, guide: guide),
            ],
          ),
        const SizedBox(height: 32),
        _ClinicsLaptop(page: page),
      ],
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.page,
    required this.title,
    required this.subtitle,
    required this.empty,
    required this.links,
  });

  final _ResourcesScreenState page;
  final String title;
  final String subtitle;
  final String empty;
  final List<Widget> links;

  @override
  Widget build(BuildContext context) {
    final failed = page._resourcesError != null;
    return LaptopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LaptopHeading(title),
          Text(subtitle, style: laptopMuted(context)),
          const SizedBox(height: 8),
          if (links.isNotEmpty)
            ...links
          else if (page._loadingResources)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LoadingShapes(rows: 2),
            )
          else
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    failed ? 'Resources could not load.' : empty,
                    style: laptopMuted(context),
                  ),
                ),
                if (failed)
                  IconButton(
                    onPressed: page._loadResources,
                    tooltip: 'Try again',
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Link extends StatelessWidget {
  const _Link({required this.title, this.text = '', required this.onTap});

  final String title;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    link: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(context.mdRadiusSm),
      focusColor: Colors.transparent,
      child: FocusRing(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: laptopStrong(context),
                    ),
                    if (text.isNotEmpty)
                      Text(
                        text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: laptopMuted(context),
                      ),
                  ],
                ),
              ),
              Icon(Icons.open_in_new, size: 16, color: context.mdMutedText),
            ],
          ),
        ),
      ),
    ),
  );
}

class _GuideLaptop extends StatelessWidget {
  const _GuideLaptop({required this.page, required this.guide});

  final _ResourcesScreenState page;
  final Map<String, dynamic> guide;

  @override
  Widget build(BuildContext context) {
    final reason = '${guide['recommendationReason'] ?? ''}'.trim();
    return Reveal(
      id: 'laptop-guide-${guide['id']}',
      child: GlassContainer(
        padding: EdgeInsets.zero,
        child: Semantics(
          link: true,
          child: InkWell(
            onTap: () => page._launchUrl('${guide['url'] ?? ''}'),
            focusColor: Colors.transparent,
            child: FocusRing(
              radius: context.mdRadiusLg,
              child: Padding(
                padding: EdgeInsets.all(LaptopScope.of(context) ? 24 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: Text(
                            '${guide['title'] ?? ''}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: laptopStrong(context),
                          ),
                        ),
                        Icon(
                          Icons.open_in_new,
                          size: 16,
                          color: context.mdMutedText,
                        ),
                      ],
                    ),
                    Text(
                      '${guide['description'] ?? ''}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: laptopMuted(context),
                    ),
                    if (reason.isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              size: 16,
                              color: context.mdMutedText,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              reason,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.5,
                                color: context.mdPrimaryText,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ClinicsLaptop extends StatelessWidget {
  const _ClinicsLaptop({required this.page});

  final _ResourcesScreenState page;

  @override
  Widget build(BuildContext context) {
    final center = page._currentCenter;
    final error = page._clinicError;
    final clinics = page._clinics;
    final km = page._radiusMeters ~/ 1000;
    final map = center == null
        ? null
        : ClipRRect(
            borderRadius: BorderRadius.circular(context.mdRadiusMd),
            child: page._clinicMap(center),
          );
    final rows = [
      for (final clinic in clinics) _ClinicRow(page: page, clinic: clinic),
    ];
    final nothing = page._loadingClinics
        ? const LoadingShapes(rows: 2)
        : Text('No clinics found here.', style: laptopMuted(context));
    return LaptopCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 4,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const LaptopHeading('Nearby clinics'),
                    Text(
                      center == null
                          ? 'Uses your location to find support near you.'
                          : page._loadingClinics
                          ? 'Looking for clinics near you.'
                          : '${clinics.length} within $km km. '
                                'Press and hold the map to search there.',
                      style: laptopMuted(context),
                    ),
                  ],
                ),
              ),
              if (center != null)
                PopupMenuButton<int>(
                  tooltip: 'Search distance: $km km',
                  icon: const Icon(Icons.tune_rounded, size: 20),
                  initialValue: page._radiusMeters,
                  onSelected: page._setRadius,
                  itemBuilder: (context) => [
                    for (final radius in page._radiusOptions)
                      PopupMenuItem(
                        value: radius,
                        child: Text('${radius ~/ 1000} km'),
                      ),
                  ],
                ),
              if (center != null)
                IconButton(
                  onPressed: page._centerOnCurrentLocation,
                  tooltip: 'Back to my location',
                  icon: const Icon(Icons.my_location_outlined, size: 20),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (error != null)
            Padding(
              padding: EdgeInsets.only(bottom: center == null ? 0 : 16),
              child: Row(
                spacing: 12,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: context.mdMutedText,
                  ),
                  Expanded(child: Text(error, style: laptopMuted(context))),
                  IconButton(
                    onPressed: center == null
                        ? page._bootstrapNearbyClinics
                        : page._loadNearbyClinics,
                    tooltip: 'Try again',
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ],
              ),
            ),
          if (center != null)
            LaptopScope.of(context)
                ? SizedBox(
                    height: 400,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [
                        Expanded(child: map!),
                        Expanded(
                          child: rows.isEmpty
                              ? Center(child: nothing)
                              : ListView(children: rows),
                        ),
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(height: 240, child: map),
                      const SizedBox(height: 8),
                      if (rows.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Center(child: nothing),
                        )
                      else
                        ...rows,
                    ],
                  )
          else if (error == null)
            const LoadingShapes(rows: 3),
        ],
      ),
    );
  }
}

/// A clinic that shows its details once it is chosen.
class _ClinicRow extends StatelessWidget {
  const _ClinicRow({required this.page, required this.clinic});

  final _ResourcesScreenState page;
  final Map<String, dynamic> clinic;

  String _text(String field) => '${clinic[field] ?? ''}'.trim();

  @override
  Widget build(BuildContext context) {
    final selected = page._selectedClinic == clinic;
    return LaptopListItem(
      selected: selected,
      onTap: () => page._selectClinic(clinic),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _text('name').isEmpty ? 'Clinic' : _text('name'),
            style: laptopStrong(context),
          ),
          Text(
            page._formatDistance(page._distanceKm(clinic)),
            style: laptopMuted(context),
          ),
          if (selected) ...[
            for (final (icon, field) in [
              (Icons.place_outlined, 'address'),
              (Icons.schedule, 'openingHours'),
              (Icons.phone_outlined, 'phone'),
              (Icons.info_outline, 'description'),
            ])
              if (_text(field).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Icon(icon, size: 16, color: context.mdMutedText),
                      ),
                      Expanded(
                        child: Text(_text(field), style: laptopMuted(context)),
                      ),
                    ],
                  ),
                ),
            if (_text('phone').isNotEmpty || _text('website').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  spacing: 8,
                  children: [
                    if (_text('phone').isNotEmpty)
                      LaptopButton(
                        label: 'Call',
                        icon: Icons.call_outlined,
                        onPressed: () => page._askToCall(clinic),
                      ),
                    if (_text('website').isNotEmpty)
                      LaptopButton(
                        label: 'Open website',
                        icon: Icons.public,
                        onPressed: () => page._askToOpenWebsite(clinic),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
