import HanlinPersistenceAdapters

public func originalSharedConversationStoreType() -> Any.Type {
    HanlinSQLiteConversationStore.self
}
