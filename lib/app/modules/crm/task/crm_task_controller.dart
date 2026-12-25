import 'dart:async';

import 'package:get/get.dart';
import 'package:multimax/app/core/utils/app_notification.dart';
import 'package:multimax/app/data/models/crm_json.dart';
import 'package:multimax/app/data/models/crm_task.dart';
import 'package:multimax/app/data/providers/crm_provider.dart';
import 'package:multimax/app/data/routes/app_routes.dart';
import 'package:multimax/app/modules/auth/authentication_controller.dart';
import 'package:multimax/app/modules/crm/crm_errors.dart';
import 'package:multimax/app/modules/crm/crm_logic.dart';

/// The signed-in user's open follow-up tasks, by due time.
class CrmTaskController extends GetxController {
  final CrmProvider crm = Get.find<CrmProvider>();

  final rows = <CrmTask>[].obs;
  final isLoading = true.obs;
  final loadError = RxnString();
  final _customers = <String, String>{}.obs;
  final _isNaming = false.obs;
  int _generation = 0;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  /// The buckets that hold a task, in order, each sorted by due time.
  List<(TaskBucket, List<CrmTask>)> get buckets {
    final now = DateTime.now();
    return [
      for (final bucket in TaskBucket.values)
        if (rows.where((task) => bucketOf(task, now) == bucket).toList()
            case final tasks when tasks.isNotEmpty)
          (
            bucket,
            tasks..sort(
              (a, b) => a.dueDate?.compareTo(b.dueDate ?? a.dueDate!) ?? 0,
            ),
          ),
    ];
  }

  /// The customer [task] is about. Its record code only stands in for a name
  /// that could not be read.
  String customerOf(CrmTask task) =>
      _customers[task.referenceDocname] ??
      (_isNaming.value && task.hasReference ? '…' : task.referenceDocname);

  Future<void> _loadCustomers() async {
    _isNaming.value = true;
    final names = await crm.customerNames(rows.toList());
    if (isClosed) return;
    _customers.addAll(names);
    _isNaming.value = false;
  }

  Future<void> load() async {
    final generation = ++_generation;
    isLoading.value = true;
    loadError.value = null;
    try {
      // All of them in one request: a page boundary would split the buckets.
      // `*`, because older servers refuse a request that names `all_day`.
      final response = await crm.list(
        CrmProvider.task,
        fields: const ['*'],
        limit: 0,
        filters: {
          'assigned_to':
              Get.find<AuthenticationController>().currentUser.value?.id ?? '',
          'status': ['not in', CrmTask.closedStatuses],
        },
        orderBy: 'due_date asc',
      );
      if (generation != _generation) return;
      rows.assignAll(
        crmRows(
          response.data is Map ? response.data['data'] : null,
        ).map(CrmTask.fromJson),
      );
      unawaited(_loadCustomers());
    } catch (error) {
      if (generation != _generation) return;
      if (rows.isEmpty) {
        loadError.value = crmErrorText(error);
      } else {
        AppNotification.error(crmErrorText(error));
      }
    } finally {
      if (generation == _generation) isLoading.value = false;
    }
  }

  void _show(CrmTask task, bool shown) {
    rows.removeWhere((row) => row.name == task.name);
    if (shown) rows.add(task);
  }

  /// The row moves at once and moves back if the server refuses.
  Future<void> setDone(CrmTask task, bool done) async {
    _show(task, !done);
    try {
      await crm.setTaskStatus(task, done: done);
    } catch (error) {
      _show(task, done);
      AppNotification.error(crmErrorText(error));
      return;
    }
    if (done) {
      AppNotification.withAction(
        'Task done',
        label: 'Undo',
        onPressed: () => setDone(task, false),
      );
    }
  }

  Future<void> open([CrmTask? task]) async {
    await Get.toNamed(
      AppRoutes.CRM_TASK_FORM,
      arguments: {
        'name': task?.name ?? '',
        'mode': task == null ? 'new' : 'view',
      },
    );
    if (!isClosed) await load();
  }
}
