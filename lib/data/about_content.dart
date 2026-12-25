// Default About text in English, Hausa and Arabic, copied from the website's
// lib/aboutContent.js (DEFAULT_ABOUT). Super Admins edit the live text in
// general_settings/about; empty or missing fields fall back to these.
// Facts confirmed by the owner on 22 Dec 2026. Keep in step with the website.
import 'dart:convert';

import 'content.dart' show Doc;

const _defaultJson = r'''{"established":"early 2000s","location":"Katsina, Katsina State","registration":"CAC/IT/8168079","photos":[],"en":{"tagline":"Faith. Knowledge. Service.","summary":"Al-Asad Education Foundation is an Islamic education and community organisation based in Katsina, Katsina State. Since the early 2000s it has taught the Qur'an and Sunnah through Tahfiz and Islamiyya classes and weekly halaqat, shared knowledge through tafsir and lectures broadcast online, on radio and on television, and stood with families in need through Ramadan support, care for orphans and widows, and skills training.","story":"Al-Asad Education Foundation began in Katsina, Katsina State, in the early 2000s as a circle of learning built around the Qur'an and the Sunnah. What started as regular lessons has grown into a registered foundation that teaches, broadcasts and serves, with the same purpose it had at the start: to spread authentic Islamic knowledge and to see it lived in the life of the community.\n\nEducation is at the heart of our work. We run Tahfiz and Islamiyya classes for children and young people, and weekly halaqat where adults study the Qur'an, hadith and the sciences of the religion with qualified teachers. We are also working towards scholarships for students who need support to continue their studies.\n\nOur tafsir sessions and weekly lectures reach far beyond the classroom. We stream them live, mostly on Facebook, and publish every session on YouTube and on this platform, so that anyone can learn at their own pace. Every Ramadan, the foundation also sponsors the broadcast of the Ramadan Tafsir on several television and radio stations.\n\nWe believe knowledge should be lived. Through Ramadan support, care for orphans and widows, and skills acquisition training, we help families meet their needs and help young people build a livelihood with dignity.\n\nThe foundation is registered with the Corporate Affairs Commission (CAC/IT/8168079) and is guided by scholars and professionals who hold themselves accountable to Allah and to the communities they serve.","mission":"To spread authentic Islamic knowledge from the Qur'an and Sunnah, to raise learners of sound faith and good character, and to serve our community through education, da'wah and practical support for those in need.","vision":"A community where everyone can learn the Qur'an and Sunnah, live by their guidance, and support one another with knowledge, compassion and dignity.","pillars":[{"title":"Education","text":"Tahfiz and Islamiyya classes, weekly halaqat for adults, and support for students to keep learning."},{"title":"Da'wah and media","text":"Tafsir and lectures streamed live and published online, and the Ramadan Tafsir sponsored on TV and radio."},{"title":"Community service","text":"Ramadan support, care for orphans and widows, and skills acquisition training for young people."}],"closing":"Al-Asad Education Foundation continues its journey with humility, purpose and trust in Allah, seeking to educate, uplift and serve, today and for generations to come."},"ha":{"tagline":"Imani. Ilimi. Hidima.","summary":"Gidauniyar Ilimi ta Al-Asad ƙungiya ce ta ilimin addinin Musulunci da hidimar al'umma da ke Katsina, Jihar Katsina. Tun farkon shekarun 2000 take koyar da Alƙur'ani da Sunnah ta makarantun Tahfiz da Islamiyya da halaƙoƙi na mako-mako, take yaɗa ilimi ta tafsiri da laccoci da ake watsawa a intanet, rediyo da talabijin, kuma take tallafa wa iyalai mabuƙata ta tallafin Ramadan, kula da marayu da zawarawa, da koyar da sana'o'i.","story":"Gidauniyar Ilimi ta Al-Asad ta fara ne a Katsina, Jihar Katsina, a farkon shekarun 2000, a matsayin da'irar karatu a kan Alƙur'ani da Sunnah. Abin da ya fara a matsayin karatu na yau da kullum ya girma ya zama gidauniya mai rajista da ke koyarwa, take watsa shirye-shirye kuma take hidima, da manufa ɗaya tun farko: yaɗa ingantaccen ilimin Musulunci da ganin an aiwatar da shi a rayuwar al'umma.\n\nIlimi shi ne ginshiƙin aikinmu. Muna gudanar da makarantun Tahfiz da Islamiyya ga yara da matasa, da halaƙoƙi na mako-mako inda manya ke karatun Alƙur'ani, Hadisi da ilimomin addini tare da malamai ƙwararru. Muna kuma aiki don samar da tallafin karatu ga ɗaliban da ke buƙatar taimako don ci gaba da karatunsu.\n\nDarussan tafsiri da laccocinmu na mako-mako suna kaiwa nesa da aji. Muna watsa su kai tsaye, galibi a Facebook, kuma muna wallafa kowane darasi a YouTube da kuma wannan dandali, domin kowa ya koya a lokacin da ya dace da shi. A kowane Ramadan kuma, gidauniyar tana ɗaukar nauyin watsa Tafsirin Ramadan a gidajen talabijin da rediyo da dama.\n\nMun yi imani cewa ilimi ana aiki da shi ne. Ta hanyar tallafin Ramadan, kula da marayu da zawarawa, da koyar da sana'o'i, muna taimaka wa iyalai su biya buƙatunsu, kuma muna taimaka wa matasa su gina sana'a cikin mutunci.\n\nGidauniyar tana da rajista da Hukumar Rajistar Kamfanoni (CAC/IT/8168079), kuma malamai da ƙwararru ne ke jagorantarta, waɗanda suke ɗaukar kansu a matsayin masu amsa wa Allah da al'ummar da suke yi wa hidima.","mission":"Yaɗa ingantaccen ilimin Musulunci daga Alƙur'ani da Sunnah, renon ɗalibai masu ingantaccen imani da kyawawan ɗabi'u, da yi wa al'ummarmu hidima ta hanyar ilimi, da'awa da taimako na zahiri ga mabuƙata.","vision":"Al'umma inda kowa zai iya koyon Alƙur'ani da Sunnah, ya rayu bisa shiriyarsu, kuma a taimaki juna da ilimi, tausayi da mutunci.","pillars":[{"title":"Ilimi","text":"Makarantun Tahfiz da Islamiyya, halaƙoƙi na mako-mako ga manya, da tallafa wa ɗalibai su ci gaba da karatu."},{"title":"Da'awa da yaɗa labarai","text":"Tafsiri da laccoci da ake watsawa kai tsaye da wallafawa a intanet, da ɗaukar nauyin Tafsirin Ramadan a talabijin da rediyo."},{"title":"Hidimar al'umma","text":"Tallafin Ramadan, kula da marayu da zawarawa, da koyar da sana'o'i ga matasa."}],"closing":"Gidauniyar Ilimi ta Al-Asad tana ci gaba da tafiyarta cikin tawali'u, manufa da dogaro ga Allah, tana neman ilmantarwa, ɗaukaka da hidima, a yau da kuma ga tsararraki masu zuwa."},"ar":{"tagline":"إيمانٌ. علمٌ. خدمةٌ.","summary":"مؤسسة الأسد التعليمية مؤسسة إسلامية تعليمية ومجتمعية مقرها مدينة كاتسينا بولاية كاتسينا. منذ أوائل الألفية الثالثة وهي تعلّم القرآن والسنة من خلال حلقات التحفيظ والمدارس الإسلامية والحلقات العلمية الأسبوعية، وتنشر العلم عبر دروس التفسير والمحاضرات التي تُبث عبر الإنترنت والإذاعة والتلفاز، وتقف مع الأسر المحتاجة بدعم رمضان ورعاية الأيتام والأرامل والتدريب على المهارات.","story":"نشأت مؤسسة الأسد التعليمية في مدينة كاتسينا بولاية كاتسينا في أوائل الألفية الثالثة حلقةً للعلم قائمة على القرآن والسنة. وما بدأ دروسًا منتظمة نما حتى صار مؤسسة مسجّلة تعلّم وتبث وتخدم، بالغاية نفسها التي قامت عليها: نشر العلم الشرعي الصحيح ورؤيته واقعًا في حياة المجتمع.\n\nالتعليم في قلب عملنا. ندير حلقات التحفيظ والمدارس الإسلامية للأطفال والشباب، وحلقات علمية أسبوعية يدرس فيها الكبار القرآن والحديث وعلوم الشريعة على أيدي معلمين مؤهلين. ونسعى كذلك إلى توفير منح دراسية للطلاب المحتاجين إلى العون لمواصلة دراستهم.\n\nتصل دروس التفسير والمحاضرات الأسبوعية إلى ما هو أبعد من قاعة الدرس؛ إذ نبثها مباشرة، وغالبًا على فيسبوك، وننشر كل درس على يوتيوب وعلى هذه المنصة ليتعلم كل أحد في الوقت الذي يناسبه. وفي كل رمضان ترعى المؤسسة بث تفسير رمضان على عدد من محطات التلفاز والإذاعة.\n\nنؤمن بأن العلم يُعمل به. فمن خلال دعم رمضان ورعاية الأيتام والأرامل والتدريب على اكتساب المهارات، نعين الأسر على قضاء حاجاتها، ونعين الشباب على بناء مصدر رزق كريم.\n\nالمؤسسة مسجّلة لدى هيئة الشؤون المؤسسية (CAC/IT/8168079)، ويقودها علماء ومهنيون يرون أنفسهم مسؤولين أمام الله وأمام المجتمعات التي يخدمونها.","mission":"نشر العلم الشرعي الصحيح من الكتاب والسنة، وتنشئة طلاب ذوي عقيدة سليمة وخلق حسن، وخدمة مجتمعنا بالتعليم والدعوة والعون العملي للمحتاجين.","vision":"مجتمعٌ يستطيع فيه كل فرد أن يتعلم القرآن والسنة، ويعيش بهديهما، ويعين بعضُه بعضًا بالعلم والرحمة والكرامة.","pillars":[{"title":"التعليم","text":"حلقات التحفيظ والمدارس الإسلامية، وحلقات علمية أسبوعية للكبار، ودعم الطلاب لمواصلة التعلم."},{"title":"الدعوة والإعلام","text":"دروس التفسير والمحاضرات تُبث مباشرة وتُنشر عبر الإنترنت، ورعاية بث تفسير رمضان في التلفاز والإذاعة."},{"title":"خدمة المجتمع","text":"دعم رمضان، ورعاية الأيتام والأرامل، والتدريب على اكتساب المهارات للشباب."}],"closing":"تواصل مؤسسة الأسد التعليمية مسيرتها بتواضع وعزم وتوكل على الله، ساعيةً إلى التعليم والنهوض والخدمة، اليوم وللأجيال القادمة."}}''';

final Map<String, dynamic> _defaults = Map<String, dynamic>.from(jsonDecode(_defaultJson) as Map);

/// The About languages, English first (the default).
const aboutLangs = [('en', 'English'), ('ha', 'Hausa'), ('ar', 'العربية')];

class AboutPillar {
  const AboutPillar(this.title, this.text);
  final String title;
  final String text;
}

class AboutLang {
  AboutLang(this.m);
  final Map<String, dynamic> m;
  String get tagline => '${m['tagline']}';
  String get summary => '${m['summary']}';
  String get story => '${m['story']}';
  String get mission => '${m['mission']}';
  String get vision => '${m['vision']}';
  String get closing => '${m['closing']}';
  List<String> get paragraphs => story.split(RegExp(r'\n\s*\n')).map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
  List<AboutPillar> get pillars => [for (final p in (m['pillars'] as List)) AboutPillar('${p['title']}', '${p['text']}')];
}

class AboutPhoto {
  const AboutPhoto(this.url, this.caption);
  final String url;
  final String caption;
}

/// general_settings/about merged field by field over the defaults, so an empty
/// field never blanks the page (the same rules as the website's mergeAbout).
class AboutContent {
  AboutContent._(this.established, this.location, this.registration, this.photos, this.langs);

  factory AboutContent.from(Doc? saved) {
    final s = saved ?? const <String, dynamic>{};
    String pick(String k) => (s[k] is String && (s[k] as String).trim().isNotEmpty) ? s[k] as String : '${_defaults[k]}';
    final photos = [
      if (s['photos'] is List)
        for (final p in s['photos'] as List)
          if (p is Map && '${p['url'] ?? ''}'.isNotEmpty) AboutPhoto('${p['url']}', '${p['caption'] ?? ''}'),
    ];
    final langs = <String, AboutLang>{};
    for (final (id, _) in aboutLangs) {
      final d = Map<String, dynamic>.from(_defaults[id] as Map);
      final v = s[id] is Map ? Map<String, dynamic>.from(s[id] as Map) : const <String, dynamic>{};
      final out = <String, dynamic>{};
      for (final k in const ['tagline', 'summary', 'story', 'mission', 'vision', 'closing']) {
        out[k] = (v[k] is String && (v[k] as String).trim().isNotEmpty) ? v[k] : d[k];
      }
      final pillars = [
        if (v['pillars'] is List)
          for (final p in v['pillars'] as List)
            if (p is Map && '${p['title'] ?? ''}'.isNotEmpty) {'title': p['title'], 'text': '${p['text'] ?? ''}'},
      ];
      out['pillars'] = pillars.isNotEmpty ? pillars : d['pillars'];
      langs[id] = AboutLang(out);
    }
    return AboutContent._(pick('established'), pick('location'), pick('registration'), photos, langs);
  }

  final String established;
  final String location;
  final String registration;
  final List<AboutPhoto> photos;
  final Map<String, AboutLang> langs;

  AboutLang lang(String id) => langs[id] ?? langs['en']!;

  static const _factDefaults = {
    'en': (established: 'early 2000s', location: 'Katsina, Katsina State'),
    'ha': (established: 'farkon shekarun 2000', location: 'Katsina, Jihar Katsina'),
    'ar': (established: 'أوائل الألفية الثالثة', location: 'كاتسينا، ولاية كاتسينا'),
  };

  /// Founding date and location in [lang]: the language's own saved value, else
  /// the top-level (English) value if an admin changed it, else that language's
  /// default. Same rule as the website (PR 18).
  ({String established, String location}) factsFor(String lang, Doc? saved) {
    final s = saved ?? const <String, dynamic>{};
    final own = s[lang] is Map ? s[lang] as Map : const {};
    final d = _factDefaults[lang] ?? _factDefaults['en']!;
    String pick(String k, String def, String top, String enDef) {
      final v = own[k];
      if (v is String && v.trim().isNotEmpty) return v.trim();
      if (top != enDef) return top;
      return def;
    }
    return (
      established: pick('established', d.established, established, _factDefaults['en']!.established),
      location: pick('location', d.location, location, _factDefaults['en']!.location),
    );
  }
}

class Partner {
  const Partner(this.name, this.logo, this.url, this.description);
  final String name;
  final String? logo;
  final String? url;
  final String description;
}

/// Visible partners from general_settings/partners, in order. Empty hides the section.
List<Partner> partnerList(Doc? saved) {
  final items = [
    if (saved?['items'] is List)
      for (final p in saved!['items'] as List)
        if (p is Map && '${p['name'] ?? ''}'.isNotEmpty && p['visible'] != false) Map<String, dynamic>.from(p),
  ]..sort((a, b) => ((a['order'] as num?) ?? 0).compareTo((b['order'] as num?) ?? 0));
  String? opt(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
  return [for (final p in items) Partner('${p['name']}', opt(p['logo']), opt(p['url']), '${p['description'] ?? ''}')];
}
