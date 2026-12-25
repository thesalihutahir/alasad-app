import 'package:material_ui/material_ui.dart';

import 'uploads.dart';

/// Kinds of form fields the editor can show.
enum F { text, multiline, markdown, select, date, time, toggle, number, image, audio, pdf, youtube, video, relation, tags, multiSelect }

class FieldDef {
  const FieldDef(
    this.key,
    this.label, {
    this.type = F.text,
    this.options = const [],
    this.required = false,
    this.hint = '',
    this.folder = '',
    this.relation = '',
    this.relationById = false,
    this.relationTitleKey = '',
    this.initial,
    this.half = false,
    this.onFile,
  });

  final String key;
  final String label;
  final F type;
  final List<String> options;
  final bool required;
  final String hint;

  /// Storage folder for image / audio / pdf uploads (same as the website).
  final String folder;

  /// Parent collection for relation pickers (e.g. audio_series).
  final String relation;

  /// Store the parent's id (gallery) instead of its title (media series).
  final bool relationById;

  /// With [relationById]: also store the parent's title under this key.
  final String relationTitleKey;
  final Object? initial;

  /// Two half-width fields sit side by side.
  final bool half;

  /// Adds file details (name, size...) when a file is uploaded.
  final void Function(PickedFile file, Map<String, dynamic> data)? onFile;

  PickKind get pickKind => type == F.audio ? PickKind.audio : (type == F.pdf ? PickKind.pdf : PickKind.image);
  bool get isUpload => type == F.image || type == F.audio || type == F.pdf;
}

class CollectionDef {
  const CollectionDef({
    required this.id,
    required this.label,
    required this.plural,
    required this.icon,
    required this.fields,
    this.titleField = 'title',
    this.imageField = '',
    this.subtitle,
    this.publish = false,
    this.orderBy = 'createdAt',
    this.onCreate = const {},
    this.writeCap = 'content.write',
    this.beforeSave,
    this.batchImage = false,
    this.statusOptions = const [],
    this.settings = false,
  });

  /// A single settings document (general_settings/...): saved with merge, keys may be dotted (hero.headline).
  final bool settings;

  final String id;
  final String label;
  final String plural;
  final IconData icon;
  final List<FieldDef> fields;
  final String titleField;
  final String imageField;
  final String Function(Map<String, dynamic> d)? subtitle;

  /// Draft / Published / Scheduled like the website's Publishing panel.
  final bool publish;
  final String orderBy;

  /// Extra values written only when an item is created (counters, status...).
  final Map<String, dynamic> onCreate;
  final String writeCap;

  /// Last chance to derive fields (YouTube id, slug...). Throw a String to stop with a message.
  final void Function(Map<String, dynamic> data, bool creating)? beforeSave;

  /// Several photos can be chosen at once; one item is saved per photo.
  final bool batchImage;

  /// Simple status shown as a pill in lists (for non-publish records).
  final List<String> statusOptions;
}

const languages = ['English', 'Hausa', 'Arabic'];

String _dateOf(Map<String, dynamic> d) {
  final v = d['date'] ?? d['eventDate'];
  return v is String ? v : '';
}

String? youTubeId(String url) {
  final m = RegExp(r'^.*(youtu\.be\/|v\/|u\/\w\/|embed\/|shorts\/|live\/|watch\?v=|&v=)([^#&?]*).*').firstMatch(url.trim());
  final id = m?.group(2) ?? '';
  return id.length == 11 ? id : null;
}

/// Videos and podcast episodes: an uploaded file (videoFile) or a YouTube link, or both.
/// The uploaded file is what visitors watch; YouTube stays for older items.
void _videoSource(Map<String, dynamic> data) {
  final url = '${data['url'] ?? ''}'.trim();
  final file = data['videoFile'];
  final thumb = '${data['thumbnail'] ?? ''}';
  if (url.isEmpty) {
    if (file is! Map) throw 'Please upload the video file.';
    data['url'] = '';
    data['videoId'] = null;
    return;
  }
  final id = youTubeId(url);
  if (id == null) throw 'Paste a valid YouTube link (for example https://youtu.be/...), or clear it to use the uploaded video.';
  data['videoId'] = id;
  if (file is! Map || thumb.isEmpty) data['thumbnail'] = 'https://img.youtube.com/vi/$id/hqdefault.jpg';
}

String slugify(String text) => text.toLowerCase().trim().replaceAll(RegExp(r'\s+'), '-').replaceAll(RegExp(r'[^\w\-]+'), '').replaceAll(RegExp(r'-{2,}'), '-');

void _audioFile(PickedFile f, Map<String, dynamic> data) {
  data['fileName'] = f.name;
  data['fileSize'] = f.sizeLabel;
  if ('${data['title'] ?? ''}'.trim().isEmpty) data['title'] = f.name.replaceAll(RegExp(r'\.[^.]+$'), '');
}

void _bookFile(PickedFile f, Map<String, dynamic> data) {
  data['fileName'] = f.name;
  data['fileFormat'] = f.extension;
  data['fileSize'] = f.sizeLabel;
}

String _year() => '${DateTime.now().year}';

/// Every content type the website's Admin manages, with the same fields,
/// storage folders and defaults as the website's forms.
final Map<String, CollectionDef> collections = {
  // ---- Audio ---------------------------------------------------------------
  'audios': CollectionDef(
    id: 'audios',
    label: 'Audio',
    plural: 'Tracks',
    icon: Icons.mic_none_rounded,
    publish: true,
    subtitle: (d) => [d['series'], d['speaker']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
    onCreate: const {'plays': 0, 'downloads': 0},
    fields: [
      FieldDef('audioUrl', 'Audio file', type: F.audio, folder: 'audios', required: true, onFile: _audioFile),
      const FieldDef('title', 'Title', required: true),
      const FieldDef('category', 'Language', type: F.select, options: languages, initial: 'English', half: true),
      const FieldDef('date', 'Date', type: F.date, half: true),
      const FieldDef('series', 'Series', type: F.relation, relation: 'audio_series', hint: 'None (single track)'),
      const FieldDef('speaker', 'Speaker'),
      const FieldDef('description', 'Description', type: F.multiline),
    ],
  ),
  'audio_series': CollectionDef(
    id: 'audio_series',
    label: 'Series',
    plural: 'Series',
    icon: Icons.library_music_outlined,
    imageField: 'cover',
    subtitle: (d) => '${d['category'] ?? ''}',
    onCreate: const {'status': 'Active', 'count': 0},
    fields: const [
      FieldDef('cover', 'Cover image', type: F.image, folder: 'series_covers'),
      FieldDef('title', 'Title', required: true),
      FieldDef('category', 'Language', type: F.select, options: languages, initial: 'English'),
      FieldDef('description', 'Description', type: F.multiline),
    ],
  ),

  // ---- Video ---------------------------------------------------------------
  'videos': CollectionDef(
    id: 'videos',
    label: 'Video',
    plural: 'Videos',
    icon: Icons.smart_display_outlined,
    publish: true,
    imageField: 'thumbnail',
    subtitle: (d) => [d['playlist'], _dateOf(d)].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
    onCreate: const {'views': 0},
    beforeSave: (d, _) => _videoSource(d),
    fields: const [
      FieldDef('videoFile', 'Video file', type: F.video),
      FieldDef('url', 'YouTube link (optional with an uploaded video)', type: F.youtube, hint: 'https://youtu.be/...'),
      FieldDef('title', 'Title', required: true),
      FieldDef('category', 'Language', type: F.select, options: languages, initial: 'English', half: true),
      FieldDef('date', 'Date', type: F.date, half: true),
      FieldDef('playlist', 'Playlist', type: F.relation, relation: 'video_playlists', hint: 'None'),
      FieldDef('description', 'Description', type: F.multiline),
      FieldDef('thumbnail', 'Cover picture', type: F.image, folder: 'video_thumbnails'),
    ],
  ),
  'video_playlists': CollectionDef(
    id: 'video_playlists',
    label: 'Playlist',
    plural: 'Playlists',
    icon: Icons.video_library_outlined,
    imageField: 'cover',
    subtitle: (d) => '${d['category'] ?? ''}',
    onCreate: const {'status': 'Active', 'count': 0},
    fields: const [
      FieldDef('cover', 'Cover image', type: F.image, folder: 'playlist_covers'),
      FieldDef('title', 'Title', required: true),
      FieldDef('category', 'Language', type: F.select, options: languages, initial: 'English'),
      FieldDef('description', 'Description', type: F.multiline),
    ],
  ),

  // ---- Podcasts ------------------------------------------------------------
  'podcasts': CollectionDef(
    id: 'podcasts',
    label: 'Episode',
    plural: 'Episodes',
    icon: Icons.podcasts_rounded,
    publish: true,
    imageField: 'thumbnail',
    subtitle: (d) => [d['show'], if ('${d['episodeNumber'] ?? ''}'.isNotEmpty) 'Ep ${d['episodeNumber']}'].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
    onCreate: const {'plays': 0},
    beforeSave: (d, _) => _videoSource(d),
    fields: const [
      FieldDef('videoFile', 'Video file', type: F.video),
      FieldDef('url', 'YouTube link (optional with an uploaded video)', type: F.youtube, hint: 'https://youtu.be/...'),
      FieldDef('title', 'Title', required: true),
      FieldDef('show', 'Show', type: F.relation, relation: 'podcast_shows', hint: 'None'),
      FieldDef('episodeNumber', 'Episode', half: true),
      FieldDef('season', 'Season', half: true),
      FieldDef('category', 'Language', type: F.select, options: languages, initial: 'English', half: true),
      FieldDef('date', 'Date', type: F.date, half: true),
      FieldDef('audioUrl', 'Audio file (optional, for downloads)', type: F.audio, folder: 'podcast_audios'),
      FieldDef('description', 'Description', type: F.multiline),
      FieldDef('thumbnail', 'Cover picture', type: F.image, folder: 'video_thumbnails'),
    ],
  ),
  'podcast_shows': CollectionDef(
    id: 'podcast_shows',
    label: 'Show',
    plural: 'Shows',
    icon: Icons.radio_outlined,
    imageField: 'cover',
    subtitle: (d) => '${d['host'] ?? ''}',
    onCreate: const {'status': 'Active', 'episodeCount': 0},
    fields: const [
      FieldDef('cover', 'Cover image', type: F.image, folder: 'podcast_covers'),
      FieldDef('title', 'Title', required: true),
      FieldDef('host', 'Host', initial: 'Al-Asad Foundation'),
      FieldDef('category', 'Language', type: F.select, options: languages, initial: 'English'),
      FieldDef('description', 'Description', type: F.multiline),
    ],
  ),

  // ---- Writing -------------------------------------------------------------
  'articles': CollectionDef(
    id: 'articles',
    label: 'Article',
    plural: 'Articles',
    icon: Icons.article_outlined,
    publish: true,
    imageField: 'featuredImage',
    subtitle: (d) => [d['category'], d['author']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
    beforeSave: (d, _) {
      if ('${d['slug'] ?? ''}'.isEmpty) d['slug'] = slugify('${d['title'] ?? ''}');
      final tags = d['tags'];
      if (tags is String) d['tags'] = tags.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
      d['readTime'] = int.tryParse('${d['readTime'] ?? ''}') ?? 0;
    },
    fields: const [
      FieldDef('featuredImage', 'Featured image', type: F.image, folder: 'blog_images'),
      FieldDef('title', 'Title', required: true),
      FieldDef('language', 'Language', type: F.select, options: languages, initial: 'English', half: true),
      FieldDef('readTime', 'Read time (min)', type: F.number, half: true),
      FieldDef(
        'category',
        'Category',
        type: F.select,
        initial: 'Faith & Spirituality',
        options: ['Faith & Spirituality', 'Islam & Sufism', 'Education & Learning', 'Thoughts & Reflections', 'History & Biographies'],
      ),
      FieldDef('author', 'Author'),
      FieldDef('excerpt', 'Excerpt', type: F.multiline),
      FieldDef('body', 'Body', type: F.markdown, required: true),
      FieldDef('tags', 'Tags', type: F.tags, hint: 'Comma separated'),
      FieldDef('imageAlt', 'Image description (for screen readers)'),
      FieldDef('seoTitle', 'Search title (optional)'),
      FieldDef('seoDescription', 'Search description (optional)', type: F.multiline),
    ],
  ),
  'news': CollectionDef(
    id: 'news',
    label: 'News',
    plural: 'News',
    icon: Icons.newspaper_rounded,
    publish: true,
    titleField: 'headline',
    imageField: 'featuredImage',
    subtitle: (d) => [d['source'], _dateOf(d)].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
    beforeSave: (d, _) {
      if ('${d['slug'] ?? ''}'.isEmpty) d['slug'] = slugify('${d['headline'] ?? ''}');
    },
    fields: const [
      FieldDef('featuredImage', 'Featured image', type: F.image, folder: 'blog_images'),
      FieldDef('headline', 'Headline', required: true),
      FieldDef('language', 'Language', type: F.select, options: languages, initial: 'English', half: true),
      FieldDef('eventDate', 'Date', type: F.date, half: true),
      FieldDef('source', 'Source'),
      FieldDef('shortDescription', 'Short description', type: F.multiline),
      FieldDef('body', 'Body', type: F.markdown, required: true),
      FieldDef('imageAlt', 'Image description (for screen readers)'),
      FieldDef('seoTitle', 'Search title (optional)'),
      FieldDef('seoDescription', 'Search description (optional)', type: F.multiline),
    ],
  ),
  'research': CollectionDef(
    id: 'research',
    label: 'Research',
    plural: 'Research',
    icon: Icons.school_outlined,
    publish: true,
    titleField: 'researchTitle',
    subtitle: (d) => [d['authors'], d['publicationYear']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
    beforeSave: (d, _) {
      if ('${d['slug'] ?? ''}'.isEmpty) d['slug'] = slugify('${d['researchTitle'] ?? ''}');
      d['publicationYear'] = int.tryParse('${d['publicationYear'] ?? ''}') ?? DateTime.now().year;
    },
    fields: [
      const FieldDef('pdfUrl', 'PDF document', type: F.pdf, folder: 'research_pdfs', required: true),
      const FieldDef('researchTitle', 'Title', required: true),
      const FieldDef('language', 'Language', type: F.select, options: languages, initial: 'English', half: true),
      FieldDef('publicationYear', 'Year', type: F.number, initial: _year(), half: true),
      const FieldDef('authors', 'Authors'),
      const FieldDef('institution', 'Institution'),
      const FieldDef(
        'researchType',
        'Type',
        type: F.select,
        initial: 'Original Research',
        options: [
          'Original Research',
          'Textual Analysis',
          'Literature Review',
          'Comparative Study',
          'Historical Research',
          'Case Study',
          'Theoretical / Conceptual Study',
          'Applied Research',
          'Methodological Study',
        ],
      ),
      const FieldDef('abstract', 'Abstract', type: F.multiline),
      const FieldDef('doi', 'DOI (optional)'),
    ],
  ),

  // ---- eBooks --------------------------------------------------------------
  'ebooks': CollectionDef(
    id: 'ebooks',
    label: 'eBook',
    plural: 'eBooks',
    icon: Icons.menu_book_outlined,
    publish: true,
    imageField: 'coverUrl',
    subtitle: (d) => [d['collection'], d['author']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
    onCreate: const {'downloads': 0, 'reads': 0},
    fields: [
      const FieldDef('coverUrl', 'Cover image', type: F.image, folder: 'ebooks/covers', required: true),
      const FieldDef('fileUrl', 'Book file (PDF)', type: F.pdf, folder: 'ebooks/docs', required: true, onFile: _bookFile),
      const FieldDef('title', 'Title', required: true),
      const FieldDef('author', 'Author', initial: "Sheikh Goni Dr. Muneer Ja'afar"),
      const FieldDef('collection', 'Collection', type: F.relation, relation: 'ebook_collections', hint: 'None'),
      const FieldDef('language', 'Language', type: F.select, options: languages, initial: 'English', half: true),
      FieldDef('year', 'Year', initial: _year(), half: true),
      const FieldDef('publisher', 'Publisher', initial: 'Al-Asad Education Foundation'),
      const FieldDef('description', 'Description', type: F.multiline),
    ],
  ),
  'ebook_collections': CollectionDef(
    id: 'ebook_collections',
    label: 'Collection',
    plural: 'Collections',
    icon: Icons.collections_bookmark_outlined,
    imageField: 'cover',
    subtitle: (d) => '${d['category'] ?? ''}',
    onCreate: const {'status': 'Active', 'bookCount': 0},
    fields: const [
      FieldDef('cover', 'Cover image', type: F.image, folder: 'ebook_collection_covers'),
      FieldDef('title', 'Title', required: true),
      FieldDef('category', 'Language', type: F.select, options: languages, initial: 'English'),
      FieldDef('description', 'Description', type: F.multiline),
    ],
  ),

  // ---- Programs & events ---------------------------------------------------
  'programs': CollectionDef(
    id: 'programs',
    label: 'Program',
    plural: 'Programs',
    icon: Icons.track_changes_rounded,
    imageField: 'coverImage',
    subtitle: (d) => [d['category'], d['location']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
    statusOptions: const ['Upcoming', 'Active', 'Completed', 'Paused'],
    fields: const [
      FieldDef('coverImage', 'Cover image', type: F.image, folder: 'programs/covers'),
      FieldDef('title', 'Title', required: true),
      FieldDef('category', 'Category', type: F.select, initial: 'Educational Support', options: ['Educational Support', 'Community Development', 'Training & Innovation']),
      FieldDef('status', 'Status', type: F.select, initial: 'Active', options: ['Upcoming', 'Active', 'Completed', 'Paused'], half: true),
      FieldDef('beneficiaries', 'Beneficiaries', half: true),
      FieldDef('location', 'Location'),
      FieldDef('excerpt', 'Short summary', type: F.multiline),
      FieldDef('content', 'Full description', type: F.markdown),
    ],
  ),
  'events': CollectionDef(
    id: 'events',
    label: 'Event',
    plural: 'Events',
    icon: Icons.event_outlined,
    orderBy: 'date',
    subtitle: (d) => [d['date'], d['time'], d['location']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
    statusOptions: const ['Upcoming', 'Concluded', 'Postponed'],
    fields: const [
      FieldDef('title', 'Title', required: true),
      FieldDef('category', 'Category', type: F.select, initial: 'Community', options: ['Islamic', 'Community', 'Educational', 'Fundraiser']),
      FieldDef('date', 'Date', type: F.date, half: true),
      FieldDef('time', 'Time', type: F.time, initial: '10:00', half: true),
      FieldDef('location', 'Location'),
      FieldDef('status', 'Status', type: F.select, initial: 'Upcoming', options: ['Upcoming', 'Concluded', 'Postponed']),
      FieldDef('description', 'Description', type: F.multiline),
    ],
  ),

  // ---- Gallery -------------------------------------------------------------
  'gallery_photos': CollectionDef(
    id: 'gallery_photos',
    label: 'Photo',
    plural: 'Photos',
    icon: Icons.photo_outlined,
    publish: true,
    titleField: 'name',
    imageField: 'url',
    batchImage: true,
    subtitle: (d) => '${d['albumTitle'] ?? ''}',
    beforeSave: (d, _) {
      if ('${d['albumId'] ?? ''}'.isEmpty) {
        d['albumId'] = 'uncategorized';
        d['albumTitle'] = 'Stream';
      }
    },
    fields: const [
      FieldDef('url', 'Photo', type: F.image, folder: 'gallery', required: true),
      FieldDef('albumId', 'Album', type: F.relation, relation: 'gallery_albums', relationById: true, relationTitleKey: 'albumTitle', hint: 'No album (Stream)'),
      FieldDef('alt', 'Description'),
    ],
  ),
  'gallery_albums': CollectionDef(
    id: 'gallery_albums',
    label: 'Album',
    plural: 'Albums',
    icon: Icons.photo_album_outlined,
    imageField: 'cover',
    subtitle: (d) => '${d['description'] ?? ''}',
    onCreate: const {'status': 'Active', 'photoCount': 0},
    fields: const [
      FieldDef('cover', 'Cover image', type: F.image, folder: 'album_covers'),
      FieldDef('title', 'Title', required: true),
      FieldDef('description', 'Description', type: F.multiline),
    ],
  ),

  // ---- Super Admin directories and finance ----------------------------------
  'team_members': CollectionDef(
    id: 'team_members',
    label: 'Team member',
    plural: 'Media team',
    icon: Icons.groups_outlined,
    titleField: 'name',
    imageField: 'image',
    writeCap: 'directory.write',
    subtitle: (d) => '${d['primaryRole'] ?? ''}',
    fields: const [
      FieldDef('image', 'Photo', type: F.image, folder: 'team'),
      FieldDef('name', 'Name', required: true),
      FieldDef(
        'primaryRole',
        'Primary role',
        type: F.select,
        initial: 'Esteemed Member',
        options: ['Team Lead', 'Operations Coordinator', 'Content Manager', 'Financial Manager', 'Public Relations Officer', 'Livestream Lead', 'Creative Director', 'Esteemed Member'],
      ),
      FieldDef(
        'responsibilities',
        'Responsibilities',
        type: F.multiSelect,
        options: [
          'Livestream Operator',
          'Photographer',
          'Videographer',
          'Video Editor',
          'Audio & Sound Manager',
          'Graphic Designer',
          'Content Writer',
          'Translator / Language Editor',
          'Equipment & Assets Officer',
          'Media Quality Reviewer',
          'Media Archivist',
          'Web Content Admin',
          'Web Platform Manager',
        ],
      ),
    ],
  ),
  'leadership_members': CollectionDef(
    id: 'leadership_members',
    label: 'Leader',
    plural: 'Leadership',
    icon: Icons.workspace_premium_outlined,
    titleField: 'name',
    imageField: 'image',
    writeCap: 'directory.write',
    subtitle: (d) => '${d['position'] ?? ''}',
    fields: const [
      FieldDef('image', 'Photo', type: F.image, folder: 'leadership'),
      FieldDef('name', 'Name', required: true),
      FieldDef('position', 'Position'),
      FieldDef('visibility', 'Visibility', type: F.select, initial: 'Visible', options: ['Visible', 'Hidden']),
      FieldDef('bio', 'Biography', type: F.multiline),
    ],
  ),
  'donation_funds': CollectionDef(
    id: 'donation_funds',
    label: 'Fund',
    plural: 'Funds',
    icon: Icons.volunteer_activism_outlined,
    imageField: 'coverImage',
    writeCap: 'finance.write',
    subtitle: (d) => '${d['tagline'] ?? ''}',
    onCreate: const {'raised': 0, 'donorCount': 0},
    statusOptions: const ['Active', 'Paused', 'Closed'],
    beforeSave: (d, _) {
      d['bankDetails'] = {'bankName': d.remove('bankName') ?? '', 'accountName': d.remove('accountName') ?? '', 'accountNumber': d.remove('accountNumber') ?? ''};
    },
    fields: const [
      FieldDef('coverImage', 'Cover image', type: F.image, folder: 'funds'),
      FieldDef('title', 'Title', required: true),
      FieldDef('tagline', 'Tagline'),
      FieldDef('status', 'Status', type: F.select, initial: 'Active', options: ['Active', 'Paused', 'Closed'], half: true),
      FieldDef('visibility', 'Visibility', type: F.select, initial: 'Public', options: ['Public', 'Hidden'], half: true),
      FieldDef('description', 'Description', type: F.multiline),
      FieldDef('bankName', 'Bank name'),
      FieldDef('accountName', 'Account name'),
      FieldDef('accountNumber', 'Account number'),
    ],
  ),
};

/// The Content tab: each chip shows one or more collections.
class ContentGroup {
  const ContentGroup(this.label, this.icon, this.tabs);
  final String label;
  final IconData icon;
  final List<String> tabs;
}

const contentGroups = [
  ContentGroup('Audio', Icons.mic_none_rounded, ['audios', 'audio_series']),
  ContentGroup('Videos', Icons.smart_display_outlined, ['videos', 'video_playlists']),
  ContentGroup('Podcasts', Icons.podcasts_rounded, ['podcasts', 'podcast_shows']),
  ContentGroup('Articles', Icons.article_outlined, ['articles', 'news', 'research']),
  ContentGroup('eBooks', Icons.menu_book_outlined, ['ebooks', 'ebook_collections']),
  ContentGroup('Programs', Icons.track_changes_rounded, ['programs']),
  ContentGroup('Events', Icons.event_outlined, ['events']),
  ContentGroup('Gallery', Icons.photo_outlined, ['gallery_photos', 'gallery_albums']),
];

/// Website settings pages (Super Admins). Saved into general_settings/(page id).
final Map<String, CollectionDef> settingsPages = {
  'homepage': CollectionDef(
    id: 'general_settings',
    label: 'Homepage',
    plural: 'Homepage',
    icon: Icons.home_outlined,
    settings: true,
    writeCap: 'settings.write',
    fields: const [
      FieldDef('hero.image', 'Hero image', type: F.image, folder: 'settings'),
      FieldDef('hero.imageAlt', 'Hero image description'),
      FieldDef('hero.headline', 'Hero headline'),
      FieldDef('hero.subtext', 'Hero text', type: F.multiline),
      FieldDef('hero.primaryButtonText', 'Button text', half: true),
      FieldDef('hero.primaryButtonLink', 'Button link', half: true),
      FieldDef('ticker.enabled', 'Show announcement ticker', type: F.toggle),
      FieldDef('ticker.text', 'Ticker text'),
      FieldDef('ticker.link', 'Ticker link'),
      FieldDef('featured.audioId', 'Featured audio', type: F.relation, relation: 'audios', relationById: true, hint: 'None'),
      FieldDef('featured.articleId', 'Featured article', type: F.relation, relation: 'articles', relationById: true, hint: 'None'),
      FieldDef('sections.showUpdates', 'Show latest updates', type: F.toggle, initial: true),
      FieldDef('sections.showAudios', 'Show audio section', type: F.toggle, initial: true),
      FieldDef('sections.showLectures', 'Show lectures section', type: F.toggle, initial: true),
      FieldDef('sections.showEvents', 'Show events section', type: F.toggle, initial: true),
    ],
  ),
  'contact_info': CollectionDef(
    id: 'general_settings',
    label: 'Contact & social',
    plural: 'Contact & social',
    icon: Icons.call_outlined,
    settings: true,
    writeCap: 'settings.write',
    fields: const [
      FieldDef('address', 'Address', type: F.multiline),
      FieldDef('email', 'Email'),
      FieldDef('phone', 'Phone'),
      FieldDef('mapLatitude', 'Map latitude', half: true),
      FieldDef('mapLongitude', 'Map longitude', half: true),
      FieldDef('facebook', 'Facebook link'),
      FieldDef('twitter', 'X (Twitter) link'),
      FieldDef('instagram', 'Instagram link'),
      FieldDef('youtube', 'YouTube link'),
      FieldDef('tiktok', 'TikTok link'),
      FieldDef('telegram', 'Telegram link'),
    ],
  ),
  'site_status': CollectionDef(
    id: 'general_settings',
    label: 'Site status',
    plural: 'Site status',
    icon: Icons.power_settings_new_rounded,
    settings: true,
    writeCap: 'settings.write',
    fields: const [
      FieldDef('maintenanceMode', 'Maintenance mode (website shows "We\u2019ll be right back")', type: F.toggle),
      FieldDef('maintenanceMessage', 'Maintenance message', type: F.multiline),
      FieldDef('donationsEnabled', 'Accept donations', type: F.toggle, initial: true),
    ],
  ),
  'integrations': CollectionDef(
    id: 'general_settings',
    label: 'Analytics',
    plural: 'Analytics',
    icon: Icons.bar_chart_rounded,
    settings: true,
    writeCap: 'settings.write',
    beforeSave: _analytics,
    fields: const [
      FieldDef('gaMeasurementId', 'Google Analytics ID', hint: 'G-XXXXXXXXXX'),
      FieldDef('metaPixelId', 'Meta Pixel ID'),
    ],
  ),
};

void _analytics(Map<String, dynamic> d, bool _) {
  d['gaMeasurementId'] = '${d['gaMeasurementId'] ?? ''}'.trim().toUpperCase();
  d['metaPixelId'] = '${d['metaPixelId'] ?? ''}'.trim();
}
