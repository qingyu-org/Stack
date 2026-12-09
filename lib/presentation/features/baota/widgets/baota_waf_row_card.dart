import 'package:flutter/cupertino.dart';

import '../../../../core/localization/l10n_x.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../data/dto/baota/baota_parsing.dart';
import '../../../common/components/panel_list_card.dart';
import '../../../common/components/status_pill.dart';

class BaotaWafRowCard extends StatelessWidget {
  const BaotaWafRowCard({super.key, required this.row});

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
      if (_hasText(row, 'note')) '${row['note']}'.trim(),
      if (_hasText(row, 'remarks')) '${row['remarks']}'.trim(),
      if (_hasText(row, 'remark')) '${row['remark']}'.trim(),
      if (_hasText(row, 'limit'))
        '${l10n.baota_wafLimitLabel} ${row['limit']}'.trim(),
      if (_hasText(row, 'expire'))
        '${l10n.baota_wafExpires} ${_formatTime(row['expire'])}',
      if (_hasText(row, 'expires'))
        '${l10n.baota_wafExpires} ${_formatTime(row['expires'])}',
      if (_hasText(row, 'addtime'))
        '${l10n.baota_wafAdded} ${_formatTime(row['addtime'])}',
      if (_hasText(row, 'time'))
        '${l10n.baota_wafAdded} ${_formatTime(row['time'])}',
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
                    details.take(3).join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.35,
                      color: AppColors.secondaryLabel(context),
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

  static bool _hasText(Map<String, dynamic> row, String key) {
    final value = row[key];
    return value != null && '$value'.trim().isNotEmpty;
  }

  static String _formatTime(Object? value) {
    final text = '$value'.trim();
    final seconds = int.tryParse(text);
    if (seconds != null && seconds > 1000000000) {
      final date = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
      return _date(date);
    }
    final parsed = DateTime.tryParse(text);
    if (parsed != null) return _date(parsed);
    return text.length > 16 ? text.substring(0, 16) : text;
  }

  static String _date(DateTime date) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${date.year}-${two(date.month)}-${two(date.day)} '
        '${two(date.hour)}:${two(date.minute)}';
  }

  static bool? _status(Map<String, dynamic> row) {
    for (final key in ['open', 'status', 'enable', 'active']) {
      final value = baotaBool(row[key]);
      if (value != null) return value;
    }
    return null;
  }
}
