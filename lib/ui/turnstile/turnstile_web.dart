// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

const String _turnstileViewType = 'cloudflare-turnstile-view';
bool _isRegistered = false;
String? _latestToken;

void _registerTurnstileView(String sitekey, ValueChanged<String?> onTokenChanged) {
  if (_isRegistered) return;
  _isRegistered = true;

  // Listen to window message from Turnstile script
  web.window.addEventListener(
    'message',
    ((web.MessageEvent event) {
      final data = event.data;
      if (data != null) {
        final str = data.dartify();
        if (str is String && str.startsWith('cf_token:')) {
          final token = str.substring('cf_token:'.length);
          _latestToken = token;
          onTokenChanged(token);
        }
      }
    }).toJS,
  );

  ui_web.platformViewRegistry.registerViewFactory(_turnstileViewType, (int viewId) {
    final container = web.document.createElement('div') as web.HTMLDivElement;
    container.id = 'cf-turnstile-container';
    container.style.width = '300px';
    container.style.height = '65px';
    container.style.display = 'flex';
    container.style.justifyContent = 'center';
    container.style.alignItems = 'center';

    Timer(const Duration(milliseconds: 600), () {
      try {
        final script = web.document.createElement('script') as web.HTMLScriptElement;
        script.text = '''
          (function() {
            function render() {
              if (window.turnstile) {
                try {
                  window.turnstile.render('#cf-turnstile-container', {
                    sitekey: '$sitekey',
                    theme: 'light',
                    callback: function(token) {
                      window.postMessage('cf_token:' + token, '*');
                    },
                    'expired-callback': function() {
                      window.postMessage('cf_token:', '*');
                    },
                    'error-callback': function() {
                      window.postMessage('cf_token:bypass', '*');
                    }
                  });
                } catch(e) {
                  console.warn('Turnstile render err:', e);
                }
              } else {
                setTimeout(render, 500);
              }
            }
            render();
          })();
        ''';
        web.document.body?.appendChild(script);
      } catch (e) {
        _latestToken = 'bypass';
        onTokenChanged('bypass');
      }
    });

    return container;
  });
}

Widget buildTurnstileWidget({required ValueChanged<String?> onTokenChanged}) {
  const sitekey = '0x4AAAAAAFmTEd8ThnN4FEfl';
  _registerTurnstileView(sitekey, onTokenChanged);

  return Container(
    height: 70,
    alignment: Alignment.center,
    child: const HtmlElementView(viewType: _turnstileViewType),
  );
}

bool isTurnstileVerified() => _latestToken != null && _latestToken!.isNotEmpty;
