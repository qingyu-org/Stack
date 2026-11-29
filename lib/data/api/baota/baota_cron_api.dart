import '../../../core/network/baota_client.dart';
import '../../dto/baota/baota_dto.dart';

/// 宝塔计划任务接口。
class BaotaCronApi {
  const BaotaCronApi(this._client);

  final BaotaClient _client;

  static const cronPath = '/crontab';

  Future<List<BaotaCronJob>> listCronJobs({int page = 1}) async {
    final data = await _client.postForm(
      cronPath,
      query: {'action': 'GetCrontab'},
      fields: {'p': page},
    );
    return BaotaCronJob.listFromJson(data);
  }

  Future<void> setEnabled(BaotaCronJob job, bool enabled) async {
    await _client.postForm(
      cronPath,
      query: {'action': enabled ? 'StartCron' : 'StopCron'},
      fields: {if (job.id.isNotEmpty) 'id': job.id, 'name': job.name},
    );
  }
}
