import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';

import '../../services/forms.dart';
import '../site.dart';
import '../theme.dart';

/// "Stay connected" newsletter sign-up, as a compact card for the More tab.
class NewsletterCard extends StatefulWidget {
  const NewsletterCard({super.key});
  @override
  State<NewsletterCard> createState() => _NewsletterCardState();
}

class _NewsletterCardState extends State<NewsletterCard> {
  final _email = TextEditingController();
  bool _sending = false;
  String? _msg;
  bool _ok = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final e = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e)) {
      setState(() => _msg = 'Please enter a valid email address.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _sending = true;
      _msg = null;
    });
    final r = await Forms.submit('newsletter', {'email': e, 'source': 'android-app'}, context: context);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _ok = r.ok;
      _msg = r.ok ? 'Thank you for subscribing! Please check your inbox.' : r.message;
      if (r.ok) _email.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(40), borderSide: const BorderSide(color: Color(0xFFEDE6DC)));
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: Brand.gold.withValues(alpha: 0.12), shape: BoxShape.circle),
                child: const Icon(Icons.mail_outline_rounded, color: Brand.gold, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text('Stay connected', style: agencyStyle(22))),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Get updates on lectures, community programs and ways to get involved.',
            style: TextStyle(fontSize: 12.5, height: 1.5, color: Brand.gray),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sending ? null : _submit(),
                  style: const TextStyle(fontSize: 14, color: Brand.brownDark),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: tr('Your email address'),
                    hintStyle: const TextStyle(color: Brand.lightGray, fontSize: 13.5),
                    filled: true,
                    fillColor: Brand.sand,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                    border: border,
                    enabledBorder: border,
                    focusedBorder: border.copyWith(borderSide: const BorderSide(color: Brand.gold)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 46,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder(), padding: const EdgeInsets.symmetric(horizontal: 18)),
                  onPressed: _sending ? null : _submit,
                  child: _sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Subscribe', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
          if (_msg != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_msg!, style: TextStyle(color: _ok ? const Color(0xFF15803D) : const Color(0xFFDC2626), fontSize: 12.5)),
            ),
          const SizedBox(height: 10),
          const Text('We respect your privacy. No spam, ever.', style: TextStyle(color: Brand.muted, fontSize: 10.5)),
        ],
      ),
    );
  }
}
