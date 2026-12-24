import 'package:flutter/material.dart';
import '../l10n/l10n.dart';

class PromiseText {
  PromiseText._();

  static const title = TextStyle(
    color: Colors.white,
    fontFamily: 'Inter',
    fontSize: 15,
    fontWeight: FontWeight.w600,
  );

  static const body = TextStyle(
    color: Colors.white54,
    fontFamily: 'Inter',
    fontSize: 13,
    height: 1.4,
  );
}

class PromiseRow extends StatelessWidget {
  const PromiseRow(this.icon, this.title, this.body, {super.key});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white, size: 22),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: PromiseText.title),
                const SizedBox(height: 3),
                Text(body, style: PromiseText.body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PromiseList extends StatelessWidget {
  const PromiseList({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PromiseRow(
          Icons.person_off_outlined,
          l.promiseNoAccountTitle,
          l.promiseNoAccountBody,
        ),
        PromiseRow(
          Icons.smartphone_rounded,
          l.promiseLocalTitle,
          l.promiseLocalBody,
        ),
        PromiseRow(
          Icons.lock_outline_rounded,
          l.promiseFilesTitle,
          l.promiseFilesBody,
        ),
        PromiseRow(
          Icons.visibility_off_outlined,
          l.promiseTrackingTitle,
          l.promiseTrackingBody,
        ),
      ],
    );
  }
}
