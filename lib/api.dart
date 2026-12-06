import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Change ONLY this line when the server moves (e.g. to a paid server).
const String kBase = 'https://glowsalon2026.runasp.net';

class Res {
  final bool ok;
  final int status;
  final dynamic data;
  Res(this.ok, this.status, this.data);
  String get error => (data is Map && data['error'] != null) ? data['error'].toString() : 'Something went wrong. Please try again.';
}

class Api {
  static String? token;
  static String role = '';
  static String name = '';
  static final ValueNotifier<int> tick = ValueNotifier<int>(0);

  static bool seen = false;
  static int? get uid {
    try {
      final s = utf8.decode(base64Url.decode(base64Url.normalize(token!.split('.')[1])));
      final v = (jsonDecode(s) as Map)['uid'];
      return v is int ? v : int.tryParse('$v');
    } catch (_) {
      return null;
    }
  }

  static Future<void> markSeen() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('seen', true);
    seen = true;
    tick.value++;
  }

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    token = p.getString('token');
    role = p.getString('role') ?? '';
    name = p.getString('name') ?? '';
    seen = p.getBool('seen') ?? false;
  }

  static Future<void> save(String? t, String r, String n) async {
    final p = await SharedPreferences.getInstance();
    token = t;
    role = r;
    name = n;
    if (t == null) {
      await p.remove('token');
      await p.remove('role');
      await p.remove('name');
    } else {
      await p.setString('token', t);
      await p.setString('role', r);
      await p.setString('name', n);
    }
    tick.value++;
  }

  static Future<Res> call(String method, String path, {Object? body}) async {
    try {
      final h = <String, String>{'Content-Type': 'application/json'};
      if (token != null) h['Authorization'] = 'Bearer $token';
      final u = Uri.parse(kBase + path);
      final b = body == null ? null : jsonEncode(body);
      http.Response r;
      if (method == 'POST') {
        r = await http.post(u, headers: h, body: b);
      } else if (method == 'PUT') {
        r = await http.put(u, headers: h, body: b);
      } else {
        r = await http.get(u, headers: h);
      }
      dynamic d;
      try {
        d = jsonDecode(r.body);
      } catch (_) {}
      if (r.statusCode == 401 && token != null) await save(null, '', '');
      return Res(r.statusCode >= 200 && r.statusCode < 300, r.statusCode, d);
    } catch (e) {
      return Res(false, 0, {'error': 'Cannot reach the server. Check your internet and try again.'});
    }
  }

  static Future<Res> get(String p) => call('GET', p);
  static Future<Res> post(String p, [Object? b]) => call('POST', p, body: b);
}
