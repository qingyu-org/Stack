import 'package:flutter_test/flutter_test.dart';
import 'package:featherstack/data/dto/baota/baota_dto.dart';

void main() {
  group('BaotaDockerContainer', () {
    test('parses container list ports returned as a docker map', () {
      final container = BaotaDockerContainer.fromJson({
        'id': 'abc',
        'name': '/nginx-web',
        'image': 'nginx:latest',
        'state': 'running',
        'ports': {
          '80/tcp': [
            {'HostIp': '0.0.0.0', 'HostPort': '8080'},
          ],
          '443/tcp': [
            {'HostIp': '0.0.0.0', 'HostPort': '8443'},
          ],
        },
      });

      expect(container.name, 'nginx-web');
      expect(container.isRunning, isTrue);
      expect(container.ports, ['8080 → 80/tcp', '8443 → 443/tcp']);
    });
  });

  group('BaotaDockerContainerConfig', () {
    test('builds create and update payloads with separate field names', () {
      const config = BaotaDockerContainerConfig(
        id: 'abc',
        name: 'web',
        image: 'nginx:alpine',
        ports: {'80/tcp': '8080'},
        volumes: '/data:/usr/share/nginx/html:ro',
        environment: 'TZ=Asia/Shanghai\nAPP_ENV=prod',
        restartPolicy: 'on-failure',
        memoryLimit: '256MB',
        memoryReservation: '64MB',
        entrypoint: '/docker-entrypoint.sh',
        labels: 'app=web',
        cpuQuota: 0.5,
        tty: true,
      );

      final create = config.toCreatePayload();
      expect(create['name'], 'web');
      expect(create['image'], 'nginx:alpine');
      expect(create['ports'], {'80/tcp': '8080'});
      expect(create['volumes'], {
        '/data': {'bind': '/usr/share/nginx/html', 'mode': 'ro'},
      });
      expect(create['restart_policy'], {
        'Name': 'on-failure',
        'MaximumRetryCount': 5,
      });
      expect(create['tty'], '1');
      expect(create['mem_limit'], '256MB');

      final update = config.toUpdatePayload();
      expect(update['id'], 'abc');
      expect(update['new_name'], 'web');
      expect(update['new_port'], {'80/tcp': '8080'});
      expect(update['new_volumes'], {
        '/data': {'bind': '/usr/share/nginx/html', 'mode': 'ro'},
      });
      expect(update['new_memory_limit'], isNull);
      expect(update['new_mem_limit'], '256MB');
      expect(update['new_mem_reservation'], '64MB');
      expect(update['new_entrypoint'], '/docker-entrypoint.sh');
      expect(update['new_labels'], 'app=web');
    });

    test('parses Windows paths and named volumes without losing the mount', () {
      const config = BaotaDockerContainerConfig(
        volumes: 'C:\data:/app:ro\nmyvol:/data\nmyvol2:/data2:ro',
      );

      expect(config.toCreatePayload()['volumes'], {
        'C:\data': {'bind': '/app', 'mode': 'ro'},
        'myvol': {'bind': '/data', 'mode': 'rw'},
        'myvol2': {'bind': '/data2', 'mode': 'ro'},
      });
    });

    test('restores named volumes from docker inspect Mounts', () {
      final config = BaotaDockerContainerConfig.fromInspect({
        'Id': 'abc',
        'Name': '/web',
        'Config': {'Image': 'nginx:latest'},
        'HostConfig': {
          'Binds': ['/host/data:/app/data:rw'],
        },
        'Mounts': [
          {
            'Type': 'volume',
            'Name': 'web-assets',
            'Source': '/var/lib/docker/volumes/web-assets/_data',
            'Destination': '/usr/share/nginx/html',
            'RW': true,
          },
          {
            'Type': 'bind',
            'Source': '/host/data',
            'Destination': '/app/data',
            'RW': true,
          },
        ],
      });

      expect(
        config.volumes,
        '/host/data:/app/data:rw\nweb-assets:/usr/share/nginx/html:rw',
      );
    });

    test('flags loopback-only port bindings as unsafe to edit', () {
      final config = BaotaDockerContainerConfig.fromInspect({
        'Id': 'abc',
        'Name': '/web',
        'Config': {'Image': 'nginx:latest'},
        'NetworkSettings': {
          'Ports': {
            '80/tcp': [
              {'HostIp': '127.0.0.1', 'HostPort': '8080'},
            ],
          },
        },
      });

      expect(config.hasRestrictedPortBindings, isTrue);
      expect(config.ports, {'80/tcp': '8080'});
    });

    test('all-interface port bindings remain editable', () {
      final config = BaotaDockerContainerConfig.fromInspect({
        'Id': 'abc',
        'Name': '/web',
        'Config': {'Image': 'nginx:latest'},
        'NetworkSettings': {
          'Ports': {
            '80/tcp': [
              {'HostIp': '0.0.0.0', 'HostPort': '8080'},
            ],
          },
        },
      });

      expect(config.hasRestrictedPortBindings, isFalse);
    });

    test('restores form values from docker inspect', () {
      final config = BaotaDockerContainerConfig.fromInspect({
        'Id': 'abc',
        'Name': '/web',
        'Config': {
          'Image': 'nginx:latest',
          'Cmd': ['nginx', '-g', 'daemon off;'],
          'Entrypoint': ['/docker-entrypoint.sh'],
          'Env': ['TZ=Asia/Shanghai', 'APP_ENV=prod'],
          'Labels': {'com.docker.compose.project': 'demo'},
          'Tty': true,
          'OpenStdin': false,
        },
        'HostConfig': {
          'CpuQuota': 50000,
          'Memory': 268435456,
          'MemoryReservation': 0,
          'PublishAllPorts': false,
          'AutoRemove': false,
          'Privileged': true,
          'Binds': ['/data:/app/data:rw'],
          'RestartPolicy': {'Name': 'unless-stopped'},
        },
        'NetworkSettings': {
          'Ports': {
            '80/tcp': [
              {'HostIp': '0.0.0.0', 'HostPort': '8080'},
            ],
          },
          'Networks': {
            'bridge': {'IPAddress': '172.17.0.2'},
          },
        },
      });

      expect(config.id, 'abc');
      expect(config.name, 'web');
      expect(config.image, 'nginx:latest');
      expect(config.command, 'nginx -g daemon off;');
      expect(config.entrypoint, '/docker-entrypoint.sh');
      expect(config.ports, {'80/tcp': '8080'});
      expect(config.volumes, '/data:/app/data:rw');
      expect(config.cpuQuota, 0.5);
      expect(config.memoryLimit, '256MB');
      expect(config.network, 'bridge');
      expect(config.ipAddress, '172.17.0.2');
      expect(config.tty, isTrue);
      expect(config.privileged, isTrue);
      expect(config.fromCompose, isTrue);
    });
  });
}
