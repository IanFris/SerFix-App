import 'dart:async';

import 'package:flutter/material.dart';

import 'chat/message_list.dart';
import 'warranty/warranty_list.dart';

/// Halaman sekunder (percakapan, garansi) yang dibuka dari Bantuan/Beranda.
Future<void> _openSubPage(BuildContext context, String title, Widget child) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: child,
      ),
    ));

void openConversations(BuildContext context) =>
    _openSubPage(context, 'Percakapan', const MessageList(showHeading: false));

void openWarranties(BuildContext context) => _openSubPage(
    context, 'Garansi saya', const WarrantyList(showHeading: false));
