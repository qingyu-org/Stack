import 'package:flutter/cupertino.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_parsing.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/status_pill.dart';

class BaotaWafRowCard extends StatelessWidget {
  const BaotaWafRowCard({super.key, required this.row});

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final title = _firstString(row, [
      'name',
      'ps',
      'url',
      'ip',
      'siteName',
      'domain',
      'country',
      'title',
      'start_ip',
      'rule_name',
    ]);
    final status = _status(row);
    final details = <String>[
      for (final entry in row.entries)
        if (entry.key != 'name' &&
            entry.key != 'ps' &&
            entry.key != 'url' &&
            entry.key != 'ip' &&
            entry.key != 'siteName' &&
            entry.key != 'domain' &&
            entry.key != 'country' &&
            entry.key != 'title' &&
            entry.key != 'start_ip' &&
            entry.key != 'rule_name' &&
            entry.key != 'status' &&
            entry.key != 'open' &&
            _scalar(entry.value))
          '${entry.key}: ${entry.value}',
    ];
    return PanelListCard(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.label(context),
                  ),
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    details.take(4).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.35,
                      color: AppColors.tertiaryLabel(context),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (status != null) ...[
            const SizedBox(width: 8),
            StatusPill(label: status ? 'ON' : 'OFF', active: status),
          ],
        ],
      ),
    );
  }

  static String _firstString(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value != null && '$value'.trim().isNotEmpty) return '$value'.trim();
    }
    return '—';
  }

  static bool? _status(Map<String, dynamic> row) {
    for (final key in ['open', 'status', 'enable', 'active']) {
      final value = baotaBool(row[key]);
      if (value != null) return value;
    }
    return null;
  }

  static bool _scalar(Object? value) {
    return value == null || value is String || value is num || value is bool;
  }
}
