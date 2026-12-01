import 'package:flutter/material.dart';

import '../../../core/responsive/breakpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/widgets/app_card.dart';
import '../../../shared/widgets/brand_header.dart';
import '../../guide/domain/guide_models.dart';
import '../../guide/presentation/app_guide_card.dart';

/// Localized Help & Support screen (DEC-07 / Workstream 5).
///
/// Covers parent/child accounts, child linking, missions, Stars/XP/rewards,
/// earned video time & carry-forward, video safety, and account deletion.
/// The only contact shown is the owner-approved support address
/// ([supportEmail]); no phone numbers or response-time promises.
class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  /// Owner-approved support and help address.
  static const supportEmail = 'hello@balkavach.tech';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final code = Localizations.localeOf(context).languageCode;
    final faqs = _faqsFor(code);

    return Scaffold(
      appBar: AppBar(title: BrandTitle(title: l10n.settingsHelpTitle)),
      body: ScrollablePage(
        spacing: AppSpacing.md,
        children: [
          AppCard(
            key: const Key('help.intro'),
            color: context.colors.surfaceContainerLow,
            elevated: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xs,
              children: [
                Text(l10n.settingsHelpTitle, style: context.text.titleLarge),
                Text(
                  l10n.settingsHelpSubtitle,
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const AppGuideCard(
            key: Key('help.appGuide'),
            mode: GuideMode.parent,
            buttonKey: Key('help.appGuide.parentTour'),
          ),
          for (var i = 0; i < faqs.length; i++)
            AppCard(
              key: Key('help.faq.$i'),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: AppSpacing.sm),
                title: Text(faqs[i].$1, style: context.text.titleMedium),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      faqs[i].$2,
                      style: context.text.bodyMedium?.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          AppCard(
            key: const Key('help.contact'),
            color: context.colors.surfaceContainerLow,
            elevated: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xs,
              children: [
                Text(l10n.helpContactTitle, style: context.text.titleMedium),
                Text(
                  l10n.helpContactBody,
                  style: context.text.bodyMedium?.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
                SelectableText(
                  supportEmail,
                  key: const Key('help.contactEmail'),
                  style: context.text.bodyLarge?.copyWith(
                    color: context.colors.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static List<(String, String)> _faqsFor(String code) => switch (code) {
    'gu' => const [
      (
        'માતા-પિતા અને બાળકના એકાઉન્ટ કેવી રીતે કામ કરે છે?',
        'માતા-પિતા તેમના ઈમેલ અને પાસવર્ડથી સાઇન ઇન કરે છે અને તેમના પરિવારમાં બાળકની પ્રોફાઇલ બનાવે છે. બાળકો ફક્ત માતા-પિતા દ્વારા બનાવેલ એકાઉન્ટ અથવા લિંક કોડથી સાઇન ઇન કરી શકે છે.',
      ),
      (
        'બાળકનું ડિવાઇસ કોડ અથવા QR દ્વારા કેવી રીતે લિંક કરવું?',
        'માતા-પિતા બાળકની પ્રોફાઇલમાંથી એક વખત ઉપયોગમાં લઈ શકાય તેવો લિંક કોડ બનાવી શકે છે. બાળકના ડિવાઇસ પર તે કોડ દાખલ કરીને સુરક્ષિત રીતે લિંક કરી શકાય છે.',
      ),
      (
        'મિશન અને માતા-પિતાની મંજૂરી કેવી રીતે કામ કરે છે?',
        'બાળક મિશન પૂર્ણ કરીને ફોટો અથવા નોંધ સબમિટ કરે છે. સ્ટાર, XP અને વિડિયો સમય માતા-પિતા મંજૂર કરે પછી જ મળે છે. દૈનિક મિશનમાં 10 સ્ટાર અને 15 XP મળે છે; તમે બનાવેલા મિશન માટે સ્ટાર અને XP તમે નક્કી કરો છો.',
      ),
      (
        'સ્ટાર, XP અને ઇનામનો ઇતિહાસ',
        'બાળકો કમાયેલા સ્ટારથી પરિવારના ઇનામો માટે વિનંતી કરી શકે છે. રદ થયેલ અથવા બદલાયેલ ઇનામોનો ઇતિહાસ પણ સુરક્ષિત રહે છે.',
      ),
      (
        'કમાયેલો વિડિયો સમય અને કેરી-ફોરવર્ડ',
        'દરેક બાળકને દરરોજ 15 મિનિટ મફત વિડિયો સમય મળે છે; ન વપરાયેલો મફત સમય બીજા દિવસે આગળ જતો નથી. દરેક મંજૂર દૈનિક મિશન 3 મિનિટ 45 સેકન્ડ (225 સેકન્ડ) ઉમેરે છે. તમે બનાવેલા મિશન માટે વિડિયો સમય તમે નક્કી કરો છો. તમે બનાવેલું પુનરાવર્તિત મિશન દરેક બાળકને દિવસમાં વધુમાં વધુ એક વખત વિડિયો સમય આપે છે; તેના સ્ટાર અને XP દરેક મંજૂરી પર મળે છે. મિશનથી મળતો વિડિયો સમય પરિવારની દૈનિક મર્યાદા સુધી જ મળે છે, અને ન વપરાયેલો કમાયેલો મિશન સમય આગળના દિવસોમાં પણ જળવાઈ રહે છે. સમય પૂરો થતાં વિડિયો બંધ થાય છે.',
      ),
      (
        'વિડિયો સલામતી',
        'માત્ર ઉંમર-યોગ્ય, મોડરેટેડ અને અધિકારો-મંજૂર કરાયેલા વિડિયો જ દેખાય છે.',
      ),
      (
        'એકાઉન્ટ ડિલીટ અને ગોપનીયતા',
        'તમે સેટિંગ્સમાંથી એકાઉન્ટ ડિલીટ કરી શકો છો. વ્યક્તિગત માહિતી અનામી કરવામાં આવે છે અને નાણાકીય/ઓડિટ ઇતિહાસ સુરક્ષિત રાખવામાં આવે છે.',
      ),
    ],
    'hi' => const [
      (
        'माता-पिता और बच्चे के खाते कैसे काम करते हैं?',
        'माता-पिता अपने ईमेल और पासवर्ड से साइन इन करते हैं और परिवार में बच्चे की प्रोफ़ाइल बनाते हैं। बच्चे केवल माता-पिता द्वारा बनाए गए खाते या लिंक कोड से साइन इन कर सकते हैं।',
      ),
      (
        'कोड या QR से बच्चे का डिवाइस कैसे लिंक करें?',
        'माता-पिता बच्चे की प्रोफ़ाइल से एक बार उपयोग होने वाला लिंक कोड बना सकते हैं। बच्चे के डिवाइस पर कोड दर्ज करके सुरक्षित रूप से लिंक किया जा सकता है।',
      ),
      (
        'मिशन और माता-पिता की स्वीकृति कैसे काम करती है?',
        'बच्चा मिशन पूरा करके फ़ोटो या नोट सबमिट करता है। स्टार, XP और वीडियो समय माता-पिता की स्वीकृति के बाद ही मिलते हैं। दैनिक मिशन पर 10 स्टार और 15 XP मिलते हैं; आपके बनाए मिशन के स्टार और XP आप तय करते हैं।',
      ),
      (
        'स्टार, XP और इनाम इतिहास',
        'बच्चे अर्जित स्टार से परिवार के इनाम का अनुरोध कर सकते हैं। बदले या हटाए गए इनामों का इतिहास भी सुरक्षित रहता है।',
      ),
      (
        'अर्जित वीडियो समय और कैरी-फ़ॉरवर्ड',
        'हर बच्चे को रोज़ 15 मिनट का निःशुल्क वीडियो समय मिलता है; बचा हुआ निःशुल्क समय अगले दिन नहीं जुड़ता। हर स्वीकृत दैनिक मिशन 3 मिनट 45 सेकंड (225 सेकंड) जोड़ता है। आपके बनाए मिशन का वीडियो समय आप तय करते हैं। आपका बनाया दोहराने वाला मिशन हर बच्चे को दिन में अधिकतम एक बार वीडियो समय देता है; उसके स्टार और XP हर स्वीकृति पर मिलते हैं। मिशन से मिलने वाला वीडियो समय परिवार की दैनिक सीमा तक ही मिलता है, और बचा हुआ अर्जित मिशन समय आगे के दिनों में भी उपलब्ध रहता है। समय खत्म होने पर वीडियो रुक जाता है।',
      ),
      (
        'वीडियो सुरक्षा',
        'केवल आयु-उपयुक्त, मॉडरेटेड और अधिकार-स्वीकृत वीडियो ही दिखाए जाते हैं।',
      ),
      (
        'खाता हटाना और गोपनीयता',
        'आप सेटिंग्स से अपना खाता हटा सकते हैं। व्यक्तिगत जानकारी को गुमनाम कर दिया जाता है और ऑडिट/लेज़र रिकॉर्ड सुरक्षित रखे जाते हैं।',
      ),
    ],
    _ => const [
      (
        'How do parent and child accounts work?',
        'Parents sign in with email and password and create child profiles for their family. Children sign in using parent-created credentials or a secure linking code.',
      ),
      (
        'How does child device linking with a code or QR work?',
        'A parent generates a short-lived, single-use linking code from the child profile. Entering that code on the child device links it safely without exposing personal data.',
      ),
      (
        'How do missions and parent approvals work?',
        'Children complete a mission and submit a photo or note. Stars, XP and video time are granted only after a parent approves. Daily missions give 10 Stars and 15 XP; for missions you create, you choose the Stars and XP.',
      ),
      (
        'How do Stars, XP, and reward history work?',
        'Children redeem earned Stars for parent-configured rewards. Past redemption records preserve reward titles and cancellation timestamps.',
      ),
      (
        'How does earned video time and carry-forward work?',
        'Each child gets 15 minutes of free video time every day; unused free time does not carry over to the next day. Each approved daily mission adds 3 minutes 45 seconds (225 seconds). For missions you create, you choose the video time. A repeating mission you create adds video time at most once per day for each child; its Stars and XP are given on every approval. Mission video time is granted up to the family\'s daily limit, and unused earned mission time carries forward to later days. Videos stop when no time is left.',
      ),
      (
        'How is video safety controlled?',
        'Only age-appropriate, moderated, rights-cleared videos appear.',
      ),
      (
        'How do account deletion and privacy work?',
        'Parents can permanently delete their account from Settings (or via https://api.balkavach.tech/delete-account). Sole-parent family data, child profiles, and uploaded task-proof photos are permanently deleted; shared families with another active parent are preserved for that parent, and only a minimal PII-free deletion receipt is retained.',
      ),
    ],
  };
}
