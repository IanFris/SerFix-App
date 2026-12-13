import 'dart:async';

import 'package:flutter/material.dart';

import '../../widgets/serfix_components.dart';
import 'chat/message_list.dart';
import 'warranty/warranty_list.dart';

/// Halaman sekunder (chat, garansi) yang dibuka dari Bantuan/Beranda.
Future<void> _openSubPage(BuildContext context, String title, Widget child) =>
    Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        appBar: SerfixAppBar(title: title),
        body: child,
      ),
    ));

void openConversations(BuildContext context) =>
    _openSubPage(context, 'Chat', const MessageList(showHeading: false));

void openWarranties(BuildContext context) =>
    _openSubPage(context, 'Garansi', const WarrantyList(showHeading: false));
