/// Cloud sync is not built. Local writes already queue rows in sync_queue;
/// a later implementation pushes them FIFO in batches of [batchSize].
abstract interface class SyncService {
  static const batchSize = 50;

  Future<void> pushPending();
}
