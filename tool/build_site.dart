// Generates the static, crawlable marketing site (landing page, guides and
// privacy policy in every app language) into build/site. The Flutter web app
// is built separately into build/site/app (see tool/build_web.sh).
//
// Usage: dart run tool/build_site.dart [--out build/site] [--base-url https://newroots.help]

import 'dart:convert';
import 'dart:io';

import 'package:newroots/features/privacy/data/privacy_policy_copy.dart';

const _defaultBaseUrl = 'https://newroots.help';
const _languages = ['en', 'es', 'zh', 'vi', 'ko', 'hi', 'ar', 'tl'];
const _rtl = {'ar'};
const _guideIds = ['healthcare', 'education', 'housing', 'safety'];

/// App feature cards on the landing page: (name key, description key, app path).
const _tools = [
  ('featureRoadmap', 'welcomeFeatureRoadmap', 'roadmap'),
  ('featureScamShield', 'welcomeFeatureScamShield', 'scamshield'),
  ('featureCareer', 'welcomeFeatureCareer', 'career'),
  ('featureHealthcare', 'welcomeFeatureHealthcare', 'healthcare/clinics'),
  ('featureEducation', 'welcomeFeatureEducation', 'education/resources'),
  ('featureEnglish', 'welcomeFeatureEnglish', 'english'),
  ('featureHousing', 'welcomeFeatureHousing', 'housing'),
  ('featureSupportGroups', 'welcomeFeatureSupportGroups', 'support-groups'),
];

final _esc = const HtmlEscape();
String e(String s) => _esc.convert(s);

late final String baseUrl;
late final Directory outDir;
final _sitemap = <_SitemapEntry>[];

void main(List<String> args) {
  String arg(String name, String fallback) {
    final i = args.indexOf(name);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
  }

  baseUrl = arg('--base-url', _defaultBaseUrl).replaceAll(RegExp(r'/$'), '');
  outDir = Directory(arg('--out', 'build/site'));
  outDir.createSync(recursive: true);

  final siteStrings = _readJson('site/strings.json');
  final privacy = {for (final c in kPrivacyPolicyCopies) c.code: c};

  for (final lang in _languages) {
    final s = _Strings(
      lang,
      Map<String, dynamic>.from(siteStrings[lang] as Map),
      _readJson('lib/l10n/app_$lang.arb'),
      privacy[lang]!.nativeName,
    );
    final guides = [
      for (final id in _guideIds)
        _readJson(
          lang == 'en'
              ? 'assets/guides/$id.json'
              : 'assets/guides/$id.$lang.json',
        ),
    ];
    _writeHome(s, guides);
    for (var i = 0; i < _guideIds.length; i++) {
      _writeGuide(s, _guideIds[i], guides[i]);
    }
    _writePrivacy(s, privacy[lang]!);
    if (lang == 'en') _write404(s);
  }

  _copy('site/styles.css', 'styles.css');
  _copy('site/images/og-image.jpg', 'images/og-image.jpg');
  _copy('assets/images/liberty.png', 'images/hero.jpg');
  _copy('assets/images/logo.png', 'images/logo.png');
  _copy('web/favicon.png', 'favicon.png');
  _copy('web/icons/Icon-192.png', 'images/icon-192.png');
  _copy('web/icons/Icon-512.png', 'images/icon-512.png');
  _writeRobots();
  _writeSitemap();
  stdout.writeln('Wrote ${_sitemap.length} pages to ${outDir.path}');
}

// ---------------------------------------------------------------------------
// Pages

void _writeHome(_Strings s, List<Map<String, dynamic>> guides) {
  final guideCards = StringBuffer();
  for (var i = 0; i < _guideIds.length; i++) {
    final g = guides[i];
    final href = _localePath(s.lang, 'guides/${_guideIds[i]}/');
    guideCards.write(
      '''
<div class="card"><h3><a href="$href">${e(g['title'])}</a></h3><p>${e(g['landingBody'])}</p><a class="more" href="$href" aria-label="${e(s['readGuide'])}">${s.arrow}</a></div>''',
    );
  }
  final toolCards = StringBuffer();
  for (final (name, desc, route) in _tools) {
    toolCards.write(
      '''
<div class="card"><h3>${e(s[name])}</h3><p>${e(s[desc])}</p><a class="more" href="/app/$route" aria-label="${e(s['openApp'])}">${s.arrow}</a></div>''',
    );
  }

  final jsonLd = [
    {
      '@context': 'https://schema.org',
      '@type': 'Organization',
      '@id': '$baseUrl/#org',
      'name': 'NewRoots',
      'url': '$baseUrl/',
      'logo': '$baseUrl/images/icon-512.png',
      'description': s['homeDescription'],
    },
    {
      '@context': 'https://schema.org',
      '@type': 'WebSite',
      'name': 'NewRoots',
      'url': '$baseUrl/',
      'inLanguage': s.lang,
      'publisher': {'@id': '$baseUrl/#org'},
    },
    {
      '@context': 'https://schema.org',
      '@type': 'WebApplication',
      'name': 'NewRoots',
      'url': '$baseUrl/app/',
      'applicationCategory': 'LifestyleApplication',
      'operatingSystem': 'Web',
      'inLanguage': _languages,
      'description': s['welcomePurpose'],
      'offers': {'@type': 'Offer', 'price': '0', 'priceCurrency': 'USD'},
      'publisher': {'@id': '$baseUrl/#org'},
    },
  ];

  final body =
      '''
<div class="hero"><div class="wrap">
<h1>${e(s['heroTitle'])}</h1>
<p class="lead">${e(s['landingPurpose'])}</p>
<div class="actions"><a class="btn light" href="/app/signup${s.langQuery}">${e(s['actionSignUp'])}</a><a class="btn outline" href="/app/auth${s.langQuery}">${e(s['actionLogIn'])}</a></div>
</div></div>
<main id="main" class="wrap">
<section class="about"><p>${e(s['welcomePurpose'])}</p></section>
<section id="guides"><h2>${e(s['guidesHeading'])}</h2><p class="sub">${e(s['guidesIntro'])}</p><div class="grid">$guideCards
</div></section>
<section id="tools"><h2>${e(s['toolsHeading'])}</h2><p class="sub">${e(s['toolsIntro'])}</p><div class="grid">$toolCards
</div></section>
<p class="disclaimer">${e(s['disclaimer'])}</p>
</main>''';

  _writePage(
    s: s,
    rel: '',
    title: s['homeTitle'],
    description: s['homeDescription'],
    body: body,
    jsonLd: jsonLd,
    sources: ['lib/l10n/app_${s.lang}.arb', 'site/strings.json'],
  );
}

void _writeGuide(_Strings s, String id, Map<String, dynamic> g) {
  final rel = 'guides/$id/';
  final title = g['title'] as String;
  final sections = (g['sections'] as List).cast<Map<String, dynamic>>();
  final toc = StringBuffer();
  final content = StringBuffer();
  for (var i = 0; i < sections.length; i++) {
    final sec = sections[i];
    final anchor = 's${i + 1}';
    toc.write('<li><a href="#$anchor">${e(sec['title'])}</a></li>');
    content.write('<section id="$anchor"><h2>${e(sec['title'])}</h2>');
    content.write(_paragraphs(sec['intro']));
    content.write(_paragraphs(sec['body']));
    for (final t in (sec['topics'] as List? ?? const []).cast<Map>()) {
      content.write('<h3>${e(t['heading'] ?? '')}</h3>');
      content.write(_paragraphs(t['paragraph']));
      final links = <String>[];
      final phone = (t['phone'] as String?)?.trim() ?? '';
      if (phone.isNotEmpty) {
        links.add(
          '<a class="btn primary small" href="tel:${e(phone)}">'
          '${e((t['phoneLabel'] as String?) ?? phone)}</a>',
        );
      }
      final url = (t['url'] as String?)?.trim() ?? '';
      if (url.isNotEmpty) {
        links.add(
          '<a href="${e(url)}" rel="noopener" target="_blank">'
          '${e(s['finderOpenWebsite'])}: ${e(Uri.parse(url).host)}</a>',
        );
      }
      if (links.isNotEmpty) {
        content.write('<p class="links">${links.join()}</p>');
      }
    }
    content.write('</section>');
  }

  final pageUrl = '$baseUrl${_localePath(s.lang, rel)}';
  final homeUrl = '$baseUrl${_localePath(s.lang, '')}';
  final jsonLd = [
    {
      '@context': 'https://schema.org',
      '@type': 'Article',
      'headline': title,
      'description': g['landingBody'],
      'inLanguage': s.lang,
      'url': pageUrl,
      'mainEntityOfPage': pageUrl,
      'image': '$baseUrl/images/og-image.jpg',
      'author': {
        '@type': 'Organization',
        'name': 'NewRoots',
        'url': '$baseUrl/',
      },
      'publisher': {
        '@type': 'Organization',
        'name': 'NewRoots',
        'logo': {'@type': 'ImageObject', 'url': '$baseUrl/images/icon-512.png'},
      },
      'dateModified': ?_lastModified(_guideSource(id, s.lang)),
    },
    {
      '@context': 'https://schema.org',
      '@type': 'BreadcrumbList',
      'itemListElement': [
        {
          '@type': 'ListItem',
          'position': 1,
          'name': 'NewRoots',
          'item': homeUrl,
        },
        {'@type': 'ListItem', 'position': 2, 'name': title, 'item': pageUrl},
      ],
    },
  ];

  final body =
      '''
<main id="main" class="wrap"><article class="doc">
<nav class="crumbs" aria-label="Breadcrumb"><a href="${_localePath(s.lang, '')}">NewRoots</a> / <a href="${_localePath(s.lang, '')}#guides">${e(s['guidesHeading'])}</a></nav>
<h1>${e(title)}</h1>
<p class="lede">${e(g['landingBody'])}</p>
<nav class="toc" aria-label="${e(s['contents'])}"><strong>${e(s['contents'])}</strong><ol>$toc</ol></nav>
$content
<aside class="cta"><h2>${e(s['guideCtaTitle'])}</h2><p>${e(s['guideCtaBody'])}</p><a class="btn light" href="/app/signup${s.langQuery}">${e(s['actionSignUp'])}</a></aside>
<p class="disclaimer">${e(s['disclaimer'])}</p>
</article></main>''';

  _writePage(
    s: s,
    rel: rel,
    title: '${s['guideTitle'].replaceAll('{title}', title)} | NewRoots',
    description: g['landingBody'] as String,
    body: body,
    jsonLd: jsonLd,
    ogType: 'article',
    sources: [_guideSource(id, s.lang)],
  );
}

void _writePrivacy(_Strings s, PrivacyPolicyCopy p) {
  final sections = StringBuffer();
  for (final sec in p.sections) {
    sections.write(
      '<section><h2>${e(sec.heading)}</h2>${_paragraphs(sec.body)}</section>',
    );
  }
  final body =
      '''
<main id="main" class="wrap"><article class="doc">
<h1>${e(p.title)}</h1>
<p class="crumbs">${e(p.updated)}</p>
${_paragraphs(p.intro)}
$sections
</article></main>''';
  _writePage(
    s: s,
    rel: 'privacy/',
    title: '${p.title} | NewRoots',
    description: s['privacyDescription'],
    body: body,
    sources: ['lib/features/privacy/data/privacy_policy_copy.dart'],
  );
}

void _write404(_Strings s) {
  final html = _layout(
    s: s,
    rel: null,
    title: '${s['notFoundTitle']} | NewRoots',
    description: s['notFoundBody'],
    body:
        '''
<main id="main" class="wrap"><article class="doc">
<h1>${e(s['notFoundTitle'])}</h1><p>${e(s['notFoundBody'])}</p>
<p class="links"><a class="btn primary" href="/">${e(s['navHome'])}</a><a class="btn primary" href="/app/">${e(s['openApp'])}</a></p>
</article></main>''',
    robots: 'noindex',
  );
  _writeFile('404.html', html);
}

// ---------------------------------------------------------------------------
// Layout

void _writePage({
  required _Strings s,
  required String rel,
  required String title,
  required String description,
  required String body,
  required List<String> sources,
  List<Map<String, dynamic>> jsonLd = const [],
  String ogType = 'website',
}) {
  final html = _layout(
    s: s,
    rel: rel,
    title: title,
    description: description,
    body: body,
    jsonLd: jsonLd,
    ogType: ogType,
  );
  final path = _localePath(s.lang, rel);
  _writeFile('${path.substring(1)}index.html', html);
  _sitemap.add(
    _SitemapEntry(
      rel,
      s.lang,
      sources
          .map(_lastModified)
          .whereType<String>()
          .fold<String?>(
            null,
            (a, b) => a == null || b.compareTo(a) > 0 ? b : a,
          ),
    ),
  );
}

String _layout({
  required _Strings s,
  required String? rel,
  required String title,
  required String description,
  required String body,
  List<Map<String, dynamic>> jsonLd = const [],
  String ogType = 'website',
  String robots = 'index, follow',
}) {
  final head = StringBuffer();
  if (rel != null) {
    final canonical = '$baseUrl${_localePath(s.lang, rel)}';
    head.writeln('<link rel="canonical" href="$canonical">');
    for (final l in _languages) {
      head.writeln(
        '<link rel="alternate" hreflang="$l" href="$baseUrl${_localePath(l, rel)}">',
      );
    }
    head.writeln(
      '<link rel="alternate" hreflang="x-default" href="$baseUrl${_localePath('en', rel)}">',
    );
    head.writeln('<meta property="og:url" content="$canonical">');
  }
  for (final ld in jsonLd) {
    head.writeln(
      '<script type="application/ld+json">${jsonEncode(ld).replaceAll('</', r'<\/')}</script>',
    );
  }

  final langLinks = StringBuffer();
  for (final l in _languages) {
    final href = rel == null ? _localePath(l, '') : _localePath(l, rel);
    final current = l == s.lang ? ' aria-current="true"' : '';
    langLinks.write(
      '<li><a href="$href" hreflang="$l" lang="$l"$current>${e(_nativeNames[l]!)}</a></li>',
    );
  }

  return '''<!DOCTYPE html>
<html lang="${s.lang}" dir="${_rtl.contains(s.lang) ? 'rtl' : 'ltr'}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${e(title)}</title>
<meta name="description" content="${e(description)}">
<meta name="robots" content="$robots">
<meta name="theme-color" content="#1B6B5A">
<link rel="icon" type="image/png" href="/favicon.png">
<link rel="apple-touch-icon" href="/images/icon-192.png">
<link rel="stylesheet" href="/styles.css">
<meta property="og:type" content="$ogType">
<meta property="og:site_name" content="NewRoots">
<meta property="og:title" content="${e(title)}">
<meta property="og:description" content="${e(description)}">
<meta property="og:image" content="$baseUrl/images/og-image.jpg">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:locale" content="${_ogLocales[s.lang]}">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="${e(title)}">
<meta name="twitter:description" content="${e(description)}">
<meta name="twitter:image" content="$baseUrl/images/og-image.jpg">
$head</head>
<body>
<a class="skip" href="#main">Skip to content</a>
<header class="site"><div class="wrap">
<a class="logo" href="${_localePath(s.lang, '')}"><img src="/images/logo.png" alt="NewRoots" width="404" height="66"></a>
<nav aria-label="Main">
<a class="nav-guides" href="${_localePath(s.lang, '')}#guides">${e(s['guidesHeading'])}</a>
<details class="lang"><summary>${e(s['language'])}: ${e(s.nativeName)}</summary><ul>$langLinks</ul></details>
<a class="btn primary small" href="/app/">${e(s['openApp'])}</a>
</nav>
</div></header>
$body
<footer class="site"><div class="wrap">
<strong>NewRoots</strong> &middot; ${e(s['tagline'])}
<ul>${langLinks.toString().replaceAll(' aria-current="true"', '')}</ul>
<a href="${_localePath(s.lang, 'privacy/')}">${e(s['authPrivacyPolicy'])}</a>
</div></footer>
</body>
</html>
''';
}

String _paragraphs(Object? text) {
  final t = (text as String? ?? '').trim();
  if (t.isEmpty) return '';
  return t
      .split(RegExp(r'\n\s*\n'))
      .map((p) => '<p>${e(p.trim()).replaceAll('\n', '<br>')}</p>')
      .join();
}

// ---------------------------------------------------------------------------
// robots.txt / sitemap.xml

void _writeRobots() {
  _writeFile(
    'robots.txt',
    'User-agent: *\nAllow: /\n\nSitemap: $baseUrl/sitemap.xml\n',
  );
}

void _writeSitemap() {
  final byRel = <String, List<_SitemapEntry>>{};
  for (final entry in _sitemap) {
    byRel.putIfAbsent(entry.rel, () => []).add(entry);
  }
  final b = StringBuffer()
    ..writeln('<?xml version="1.0" encoding="UTF-8"?>')
    ..writeln(
      '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
      'xmlns:xhtml="http://www.w3.org/1999/xhtml">',
    );
  for (final entries in byRel.values) {
    for (final entry in entries) {
      b.writeln('  <url>');
      b.writeln('    <loc>$baseUrl${_localePath(entry.lang, entry.rel)}</loc>');
      if (entry.lastmod != null) {
        b.writeln('    <lastmod>${entry.lastmod}</lastmod>');
      }
      for (final alt in entries) {
        b.writeln(
          '    <xhtml:link rel="alternate" hreflang="${alt.lang}" '
          'href="$baseUrl${_localePath(alt.lang, alt.rel)}"/>',
        );
      }
      b.writeln(
        '    <xhtml:link rel="alternate" hreflang="x-default" '
        'href="$baseUrl${_localePath('en', entry.rel)}"/>',
      );
      b.writeln('  </url>');
    }
  }
  b.writeln('</urlset>');
  _writeFile('sitemap.xml', b.toString());
}

// ---------------------------------------------------------------------------
// Helpers

class _Strings {
  _Strings(this.lang, this._site, this._arb, this.nativeName);

  final String lang;
  final Map<String, dynamic> _site;
  final Map<String, dynamic> _arb;
  final String nativeName;

  String get langQuery => lang == 'en' ? '' : '?lang=$lang';

  String get arrow => _rtl.contains(lang) ? '&larr;' : '&rarr;';

  String operator [](String key) {
    final v = _site[key] ?? _arb[key];
    if (v is! String) throw StateError('Missing string "$key" for "$lang".');
    return v;
  }
}

class _SitemapEntry {
  _SitemapEntry(this.rel, this.lang, this.lastmod);
  final String rel;
  final String lang;
  final String? lastmod;
}

final _nativeNames = {
  for (final c in kPrivacyPolicyCopies) c.code: c.nativeName,
};

const _ogLocales = {
  'en': 'en_US',
  'es': 'es_US',
  'zh': 'zh_CN',
  'vi': 'vi_VN',
  'ko': 'ko_KR',
  'hi': 'hi_IN',
  'ar': 'ar_AR',
  'tl': 'tl_PH',
};

String _localePath(String lang, String rel) =>
    lang == 'en' ? '/$rel' : '/$lang/$rel';

String _guideSource(String id, String lang) =>
    lang == 'en' ? 'assets/guides/$id.json' : 'assets/guides/$id.$lang.json';

final _lastModifiedCache = <String, String?>{};

/// Last commit date (YYYY-MM-DD) of [path], or null outside a git checkout.
String? _lastModified(String path) => _lastModifiedCache.putIfAbsent(path, () {
  try {
    final r = Process.runSync('git', ['log', '-1', '--format=%cs', '--', path]);
    final out = (r.stdout as String).trim();
    return r.exitCode == 0 && out.isNotEmpty ? out : null;
  } on ProcessException {
    return null;
  }
});

Map<String, dynamic> _readJson(String path) =>
    Map<String, dynamic>.from(jsonDecode(File(path).readAsStringSync()) as Map);

void _writeFile(String rel, String content) {
  final f = File('${outDir.path}/$rel');
  f.parent.createSync(recursive: true);
  f.writeAsStringSync(content);
}

void _copy(String from, String to) {
  final f = File('${outDir.path}/$to');
  f.parent.createSync(recursive: true);
  File(from).copySync(f.path);
}
