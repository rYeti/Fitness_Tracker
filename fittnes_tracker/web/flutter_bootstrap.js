{{flutter_js}}
{{flutter_build_config}}

// fontFallbackBaseUrl keeps the engine from fetching fonts from fonts.gstatic.com,
// which would send the visitor's IP address to Google before any consent. The files
// are in web/fallback-fonts/ (see its README). A relative URL resolves against <base href>.
_flutter.loader.load({
  config: {
    fontFallbackBaseUrl: 'fallback-fonts/',
  },
});
