import ConcordeSync from './sync'
import LocalStore from './local_store'
import SyncQueue from './sync_queue'
import { ConnectionManager } from './connection_manager'

// Main entry point for the Concorde client SDK
class Concorde {
  constructor(config = {}) {
    this.config = {
      apiUrl: config.apiUrl || '/concorde/sync',
      clientId: config.clientId || this.generateClientId(),
      userId: config.userId,
      debug: config.debug || false,
      syncInterval: config.syncInterval || 30000, // 30 seconds
      ...config
    }
    
    this.localStore = new LocalStore(this.config)
    this.syncQueue = new SyncQueue(this.localStore)
    this.connectionManager = new ConnectionManager(this.config)
    this.sync = new ConcordeSync(this)
    
    this.listeners = {
      change: [],
      sync: [],
      conflict: [],
      error: []
    }
  }
  
  async start() {
    await this.localStore.initialize()
    await this.sync.initialSync()
    
    // Start periodic sync
    this.startPeriodicSync()
    
    // Connect to WebSocket for real-time updates
    this.connectionManager.connect()
    this.connectionManager.on('sync_available', () => {
      this.sync.pull()
    })
    
    return this
  }
  
  stop() {
    this.stopPeriodicSync()
    this.connectionManager.disconnect()
  }
  
  // Data operations
  async create(modelName, attributes) {
    const id = attributes.id || this.generateId()
    const record = { ...attributes, id, _modelName: modelName }
    
    // Apply optimistically
    await this.localStore.create(modelName, record)
    
    // Queue for sync
    await this.syncQueue.addMutation({
      type: 'create',
      modelName,
      recordId: id,
      data: record
    })
    
    // Trigger sync
    this.sync.push()
    
    this.emit('change', { type: 'create', modelName, record })
    return record
  }
  
  async update(modelName, id, attributes) {
    const existing = await this.localStore.findById(modelName, id)
    if (!existing) throw new Error(`Record not found: ${modelName}#${id}`)
    
    const updated = { ...existing, ...attributes }
    
    // Apply optimistically
    await this.localStore.update(modelName, id, updated)
    
    // Queue for sync
    await this.syncQueue.addMutation({
      type: 'update',
      modelName,
      recordId: id,
      data: attributes
    })
    
    // Trigger sync
    this.sync.push()
    
    this.emit('change', { type: 'update', modelName, record: updated })
    return updated
  }
  
  async delete(modelName, id) {
    const existing = await this.localStore.findById(modelName, id)
    if (!existing) throw new Error(`Record not found: ${modelName}#${id}`)
    
    // Apply optimistically
    await this.localStore.delete(modelName, id)
    
    // Queue for sync
    await this.syncQueue.addMutation({
      type: 'delete',
      modelName,
      recordId: id,
      data: { id }
    })
    
    // Trigger sync
    this.sync.push()
    
    this.emit('change', { type: 'delete', modelName, record: existing })
    return true
  }
  
  // Query operations
  async find(modelName, id) {
    return this.localStore.findById(modelName, id)
  }
  
  async where(modelName, conditions = {}) {
    return this.localStore.where(modelName, conditions)
  }
  
  async all(modelName) {
    return this.localStore.all(modelName)
  }
  
  // Event handling
  on(event, callback) {
    if (this.listeners[event]) {
      this.listeners[event].push(callback)
    }
    return () => this.off(event, callback)
  }
  
  off(event, callback) {
    if (this.listeners[event]) {
      const index = this.listeners[event].indexOf(callback)
      if (index > -1) {
        this.listeners[event].splice(index, 1)
      }
    }
  }
  
  emit(event, data) {
    if (this.listeners[event]) {
      this.listeners[event].forEach(callback => {
        try {
          callback(data)
        } catch (error) {
          console.error('Error in event listener:', error)
        }
      })
    }
  }
  
  // Sync control
  async forceSync() {
    await this.sync.synchronize()
  }
  
  get isSyncing() {
    return this.sync.isSyncing
  }
  
  get isOnline() {
    return this.connectionManager.isConnected
  }
  
  get pendingChanges() {
    return this.syncQueue.getPendingCount()
  }
  
  // Private methods
  startPeriodicSync() {
    this.syncInterval = setInterval(() => {
      if (!this.isSyncing) {
        this.sync.synchronize()
      }
    }, this.config.syncInterval)
  }
  
  stopPeriodicSync() {
    if (this.syncInterval) {
      clearInterval(this.syncInterval)
      this.syncInterval = null
    }
  }
  
  generateClientId() {
    return 'client_' + Math.random().toString(36).substr(2, 9) + Date.now().toString(36)
  }
  
  generateId() {
    return 'id_' + Math.random().toString(36).substr(2, 9) + Date.now().toString(36)
  }
}

// Export for different module systems
export default Concorde
export { Concorde, ConcordeSync, LocalStore, SyncQueue, ConnectionManager }

// UMD export for direct browser usage
if (typeof window !== 'undefined') {
  window.Concorde = Concorde
}