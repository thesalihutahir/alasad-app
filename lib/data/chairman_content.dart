import 'content.dart';

/// The chairman's message, edited by Super Admins on the website
/// (general_settings/chairman). Mirrors the website's lib/chairmanContent.js:
/// saved fields win, the defaults fill the rest.
class ChairmanText {
  const ChairmanText(this.quote, this.paragraphs, this.lang);
  final String quote;
  final List<String> paragraphs;
  final String lang;
}

class ChairmanContent {
  ChairmanContent._(this.photo, this.name, this.role, this.signature, this._text);

  static const defaultPhoto = '/images/chairman/sheikh2.webp';
  static const labels = {'en': 'From the Chairman', 'ha': 'Daga Shugaba', 'ar': 'كلمة الرئيس'};
  static const _en = (
    quote: 'Islamic education is not merely the transfer of information, it is the cultivation of hearts, minds and conduct.',
    message:
        'Al-Asad Education Foundation was established with the conviction that true reform begins with sound knowledge, sincere intention and consistent action. Our efforts have remained focused on teaching Islam with depth, balance and relevance, while addressing the real needs of people and communities.\n\n'
        'Education should inspire responsibility, humility and service, not arrogance or division. Our work is a trust, and we remain committed to fulfilling it with integrity and excellence, seeking the pleasure of Allah above all.',
  );

  /// Hausa and Arabic drafts (shared with the website's lib/chairmanContent.js);
  /// a saved translation replaces them.
  static const _drafts = {
    'ha': (
      quote: 'Ilimin Musulunci ba isar da bayanai kawai ba ne, gina zukata ne, da tunani, da kuma halaye.',
      message:
          'An kafa Gidauniyar Ilimi ta Al-Asad ne bisa yakinin cewa gyara na gaskiya yana farawa ne da ingantaccen ilimi, da kyakkyawar niyya, da kuma aiki mai dorewa. Ayyukanmu sun ci gaba da mai da hankali kan koyar da Musulunci cikin zurfi, da daidaito, da dacewa da rayuwar yau, tare da biyan hakikanin bukatun mutane da al’ummomi.\n\n'
          'Ya kamata ilimi ya cusa sanin nauyi, da tawali’u, da son hidima, ba girman kai ko rarrabuwa ba. Aikinmu amana ne, kuma mun dukufa wajen sauke ta cikin gaskiya da kwarewa, muna neman yardar Allah sama da komai.',
    ),
    'ar': (
      quote: 'ليس التعليم الإسلامي مجرد نقلٍ للمعلومات، بل هو تهذيبٌ للقلوب والعقول والسلوك.',
      message:
          'تأسست مؤسسة الأسد التعليمية انطلاقًا من قناعةٍ راسخة بأن الإصلاح الحقيقي يبدأ بالعلم الصحيح، والنية الصادقة، والعمل المتواصل. وقد ظلت جهودنا منصبّةً على تعليم الإسلام بعمقٍ واتزانٍ وصلةٍ بالواقع، مع العناية بالاحتياجات الحقيقية للناس والمجتمعات.\n\n'
          'ينبغي للتعليم أن يغرس المسؤولية والتواضع وروح الخدمة، لا الكِبر ولا الفُرقة. إن عملنا أمانة، ونحن ماضون في أدائها بإخلاصٍ وإتقان، ابتغاءَ مرضاة الله قبل كل شيء.',
    ),
  };

  final String photo;
  final String name;
  final String role;
  final String signature;
  final Map<String, ({String quote, String message})> _text;

  /// null means: use the bundled photo.
  String? get photoUrl {
    if (photo == defaultPhoto) return null;
    if (photo.startsWith('/')) return 'https://www.alasadfoundation.org$photo';
    return photo;
  }

  factory ChairmanContent.from(Doc? saved) {
    final s = saved ?? const <String, dynamic>{};
    String str(Object? v) => v is String && v.trim().isNotEmpty ? v : '';
    final text = <String, ({String quote, String message})>{};
    for (final id in const ['en', 'ha', 'ar']) {
      final v = s[id] is Map ? s[id] as Map : const {};
      text[id] = (quote: str(v['quote']), message: str(v['message']));
    }
    for (final id in const ['ha', 'ar']) {
      final t = text[id]!;
      final d = _drafts[id]!;
      text[id] = (quote: t.quote.isEmpty ? d.quote : t.quote, message: t.message.isEmpty ? d.message : t.message);
    }
    text['en'] = (quote: text['en']!.quote.isEmpty ? _en.quote : text['en']!.quote, message: text['en']!.message.isEmpty ? _en.message : text['en']!.message);
    return ChairmanContent._(
      str(s['photo']).isEmpty ? defaultPhoto : str(s['photo']),
      str(s['name']).isEmpty ? 'Sheikh Goni Dr. Muneer Ja‘afar Katsina' : str(s['name']),
      str(s['role']).isEmpty ? 'Chairman' : str(s['role']),
      s['signature'] is String ? (s['signature'] as String).trim() : 'الشيخ منير جعفر',
      text,
    );
  }

  /// A language's own text when written, otherwise English.
  ChairmanText textFor(String lang) {
    final own = _text[lang];
    final use = lang != 'en' && own != null && (own.quote.isNotEmpty || own.message.isNotEmpty) ? lang : 'en';
    final t = _text[use]!;
    final paras = t.message.split(RegExp(r'\n\s*\n')).map((p) => p.trim()).where((p) => p.isNotEmpty).toList();
    return ChairmanText(t.quote, paras, use);
  }
}
