import 'package:flutter/material.dart';

import '../widgets/promise.dart';
import '../l10n/l10n.dart';

class CommitmentPage extends StatelessWidget {
  const CommitmentPage({super.key, this.onReadLegal, this.heading = true});

  final VoidCallback? onReadLegal;
  final bool heading;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(24, pad.top + 28, 24, pad.bottom + 24),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (heading)
                  Text(
                    context.l.navCommitment,
                    style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'Inter',
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                if (heading) const SizedBox(height: 12),
                Text(
                  context.l.promiseIntro,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontFamily: 'Inter',
                    fontSize: 15,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 32),
                const PromiseList(),
                PromiseRow(
                  Icons.update_rounded,
                  context.l.commitmentConnectionTitle,
                  context.l.commitmentConnectionBody,
                ),
                if (onReadLegal != null)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: onReadLegal,
                    child: Text(
                      context.l.readFullStatement,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                        decorationColor: Colors.white54,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
