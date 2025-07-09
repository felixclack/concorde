// LocalStore handles client-side persistence using IndexedDB
export default class LocalStore {
  constructor(config) {
    this.config = config
    this.dbName = config.dbName || 'concorde_sync'
    this.dbVersion = 1
    this.db = null
    this.inMemoryCache = new Map()
  }
  
  async initialize() {
    return new Promise((resolve, reject) => {
      const request = indexedDB.open(this.dbName, this.dbVersion)
      
      request.onerror = () => reject(request.error)
      request.onsuccess = () => {
        this.db = request.result
        this.loadIntoMemory().then(resolve).catch(reject)
      }
      
      request.onupgradeneeded = (event) => {
        const db = event.target.result
        
        // Main data store
        if (!db.objectStoreNames.contains('records')) {
          const recordStore = db.createObjectStore('records', { keyPath: '_storeKey' })
          recordStore.createIndex('modelName', '_modelName', { unique: false })
          recordStore.createIndex('modelId', ['_modelName', 'id'], { unique: true })
        }
        
        // Sync metadata store
        if (!db.objectStoreNames.contains('sync_meta')) {
          db.createObjectStore('sync_meta', { keyPath: 'key' })
        }
        
        // Mutations queue store
        if (!db.objectStoreNames.contains('mutations')) {
          const mutationStore = db.createObjectStore('mutations', { keyPath: '_id', autoIncrement: true })
          mutationStore.createIndex('status', 'status', { unique: false })
        }
      }
    })
  }
  
  async loadIntoMemory() {
    const tx = this.db.transaction(['records'], 'readonly')
    const store = tx.objectStore('records')
    const request = store.getAll()
    
    return new Promise((resolve, reject) => {
      request.onsuccess = () => {
        const records = request.result
        this.inMemoryCache.clear()
        
        records.forEach(record => {
          const modelName = record._modelName
          if (!this.inMemoryCache.has(modelName)) {
            this.inMemoryCache.set(modelName, new Map())
          }
          this.inMemoryCache.get(modelName).set(record.id, record)
        })
        
        resolve()
      }
      request.onerror = () => reject(request.error)
    })
  }
  
  async create(modelName, record) {
    const storeKey = `${modelName}:${record.id}`
    const recordToStore = {
      ...record,
      _modelName: modelName,
      _storeKey: storeKey,
      _createdAt: new Date().toISOString(),
      _updatedAt: new Date().toISOString()
    }
    
    // Update in-memory cache
    if (!this.inMemoryCache.has(modelName)) {
      this.inMemoryCache.set(modelName, new Map())
    }
    this.inMemoryCache.get(modelName).set(record.id, recordToStore)
    
    // Persist to IndexedDB
    const tx = this.db.transaction(['records'], 'readwrite')
    const store = tx.objectStore('records')
    store.put(recordToStore)
    
    return new Promise((resolve, reject) => {
      tx.oncomplete = () => resolve(recordToStore)
      tx.onerror = () => reject(tx.error)
    })
  }
  
  async update(modelName, id, attributes) {
    const existing = await this.findById(modelName, id)
    if (!existing) throw new Error(`Record not found: ${modelName}#${id}`)
    
    const updated = {
      ...existing,
      ...attributes,
      _updatedAt: new Date().toISOString()
    }
    
    // Update in-memory cache
    this.inMemoryCache.get(modelName).set(id, updated)
    
    // Persist to IndexedDB
    const tx = this.db.transaction(['records'], 'readwrite')
    const store = tx.objectStore('records')
    store.put(updated)
    
    return new Promise((resolve, reject) => {
      tx.oncomplete = () => resolve(updated)
      tx.onerror = () => reject(tx.error)
    })
  }
  
  async delete(modelName, id) {
    const storeKey = `${modelName}:${id}`
    
    // Remove from in-memory cache
    if (this.inMemoryCache.has(modelName)) {
      this.inMemoryCache.get(modelName).delete(id)
    }
    
    // Remove from IndexedDB
    const tx = this.db.transaction(['records'], 'readwrite')
    const store = tx.objectStore('records')
    store.delete(storeKey)
    
    return new Promise((resolve, reject) => {
      tx.oncomplete = () => resolve(true)
      tx.onerror = () => reject(tx.error)
    })
  }
  
  async findById(modelName, id) {
    // Check in-memory cache first
    if (this.inMemoryCache.has(modelName)) {
      return this.inMemoryCache.get(modelName).get(id) || null
    }
    return null
  }
  
  async where(modelName, conditions = {}) {
    const allRecords = await this.all(modelName)
    
    return allRecords.filter(record => {
      return Object.entries(conditions).every(([key, value]) => {
        return record[key] === value
      })
    })
  }
  
  async all(modelName) {
    if (this.inMemoryCache.has(modelName)) {
      return Array.from(this.inMemoryCache.get(modelName).values())
    }
    return []
  }
  
  async getSyncMetadata(key) {
    const tx = this.db.transaction(['sync_meta'], 'readonly')
    const store = tx.objectStore('sync_meta')
    const request = store.get(key)
    
    return new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result?.value)
      request.onerror = () => reject(request.error)
    })
  }
  
  async setSyncMetadata(key, value) {
    const tx = this.db.transaction(['sync_meta'], 'readwrite')
    const store = tx.objectStore('sync_meta')
    store.put({ key, value })
    
    return new Promise((resolve, reject) => {
      tx.oncomplete = () => resolve()
      tx.onerror = () => reject(tx.error)
    })
  }
  
  async clear() {
    // Clear in-memory cache
    this.inMemoryCache.clear()
    
    // Clear IndexedDB
    const tx = this.db.transaction(['records', 'sync_meta', 'mutations'], 'readwrite')
    tx.objectStore('records').clear()
    tx.objectStore('sync_meta').clear()
    tx.objectStore('mutations').clear()
    
    return new Promise((resolve, reject) => {
      tx.oncomplete = () => resolve()
      tx.onerror = () => reject(tx.error)
    })
  }
  
  // Multi-tab synchronization using BroadcastChannel
  setupMultiTabSync() {
    if (typeof BroadcastChannel !== 'undefined') {
      this.channel = new BroadcastChannel('concorde_sync_channel')
      
      this.channel.onmessage = (event) => {
        if (event.data.type === 'data_changed') {
          // Reload affected data
          this.loadIntoMemory()
        }
      }
    }
  }
  
  notifyOtherTabs() {
    if (this.channel) {
      this.channel.postMessage({ type: 'data_changed' })
    }
  }
}