// ConcordeSync handles the synchronization logic between client and server
export default class ConcordeSync {
  constructor(concorde) {
    this.concorde = concorde
    this.config = concorde.config
    this.localStore = concorde.localStore
    this.syncQueue = concorde.syncQueue
    this.isSyncing = false
    this.lastSyncId = null
  }
  
  async initialSync() {
    // Load last sync ID from storage
    this.lastSyncId = await this.localStore.getSyncMetadata('lastSyncId') || 0
    
    // Initialize sync queue
    await this.syncQueue.initialize(this.localStore.db)
    
    // Perform initial pull
    await this.pull()
  }
  
  async synchronize() {
    if (this.isSyncing) return
    
    this.isSyncing = true
    this.concorde.emit('sync', { status: 'started' })
    
    try {
      // First push any pending changes
      await this.push()
      
      // Then pull latest changes
      await this.pull()
      
      this.concorde.emit('sync', { status: 'completed' })
    } catch (error) {
      this.concorde.emit('error', { type: 'sync', error })
      throw error
    } finally {
      this.isSyncing = false
    }
  }
  
  async push() {
    const pendingMutations = await this.syncQueue.getPendingMutations()
    if (pendingMutations.length === 0) return
    
    // Filter out mutations that should wait for retry
    const mutationsToSend = pendingMutations.filter(m => {
      if (m.retryAfter) {
        return new Date(m.retryAfter) <= new Date()
      }
      return true
    })
    
    if (mutationsToSend.length === 0) return
    
    // Mark mutations as sent
    for (const mutation of mutationsToSend) {
      await this.syncQueue.markMutationSent(mutation._id)
    }
    
    // Prepare mutations for server
    const serverMutations = mutationsToSend.map(m => ({
      client_mutation_id: m.clientMutationId,
      record_type: m.modelName,
      record_id: m.recordId,
      operation: m.type,
      data: m.data
    }))
    
    try {
      const response = await this.sendPushRequest(serverMutations)
      
      // Process accepted mutations
      for (const accepted of response.accepted || []) {
        const mutation = mutationsToSend.find(m => 
          m.clientMutationId === accepted.client_mutation_id
        )
        if (mutation) {
          await this.syncQueue.markMutationCompleted(mutation._id, accepted)
        }
      }
      
      // Process rejected mutations
      for (const rejected of response.rejected || []) {
        const mutation = mutationsToSend.find(m => 
          m.clientMutationId === rejected.client_mutation_id
        )
        if (mutation) {
          await this.syncQueue.markMutationFailed(mutation._id, rejected.error)
          
          // Emit conflict event if it's a conflict error
          if (rejected.error && rejected.error.includes('conflict')) {
            this.concorde.emit('conflict', {
              mutation,
              error: rejected.error
            })
          }
        }
      }
      
      // Clean up completed mutations periodically
      await this.syncQueue.clearCompleted()
      
    } catch (error) {
      // Mark all mutations as failed
      for (const mutation of mutationsToSend) {
        await this.syncQueue.markMutationFailed(mutation._id, error.message)
      }
      throw error
    }
  }
  
  async pull() {
    try {
      const response = await this.sendPullRequest(this.lastSyncId)
      const changes = response.changes || []
      
      // Apply changes in order
      for (const change of changes) {
        await this.applyServerChange(change)
      }
      
      // Update last sync ID
      if (response.last_change_id) {
        this.lastSyncId = response.last_change_id
        await this.localStore.setSyncMetadata('lastSyncId', this.lastSyncId)
      }
      
      // Notify about sync completion
      if (changes.length > 0) {
        this.concorde.emit('sync', { 
          status: 'pulled', 
          changeCount: changes.length 
        })
      }
      
    } catch (error) {
      console.error('Pull failed:', error)
      throw error
    }
  }
  
  async applyServerChange(change) {
    const { record_type, record_id, operation, data } = change
    
    try {
      switch (operation) {
        case 'create':
          // Check if we already have this record (from our own mutation)
          const existing = await this.localStore.findById(record_type, record_id)
          if (!existing) {
            await this.localStore.create(record_type, { ...data, id: record_id })
          }
          break
          
        case 'update':
          const record = await this.localStore.findById(record_type, record_id)
          if (record) {
            await this.localStore.update(record_type, record_id, data)
          } else {
            // Record doesn't exist locally, create it
            await this.localStore.create(record_type, { ...data, id: record_id })
          }
          break
          
        case 'delete':
          await this.localStore.delete(record_type, record_id)
          break
          
        case 'merge':
          // Apply merged data from server (conflict resolution result)
          const mergeTarget = await this.localStore.findById(record_type, record_id)
          if (mergeTarget) {
            await this.localStore.update(record_type, record_id, data)
          }
          break
      }
      
      // Notify about the change
      this.concorde.emit('change', {
        type: operation,
        modelName: record_type,
        recordId: record_id,
        source: 'server'
      })
      
    } catch (error) {
      console.error('Failed to apply server change:', error, change)
      this.concorde.emit('error', { 
        type: 'apply_change', 
        change, 
        error 
      })
    }
  }
  
  async sendPushRequest(mutations) {
    const response = await fetch(`${this.config.apiUrl}/push`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Concorde-Client-ID': this.config.clientId
      },
      credentials: 'same-origin',
      body: JSON.stringify({ mutations })
    })
    
    if (!response.ok) {
      throw new Error(`Push failed: ${response.status} ${response.statusText}`)
    }
    
    return response.json()
  }
  
  async sendPullRequest(sinceId) {
    const url = new URL(`${this.config.apiUrl}/pull`, window.location.origin)
    url.searchParams.append('since_id', sinceId || 0)
    
    const response = await fetch(url, {
      method: 'GET',
      headers: {
        'X-Concorde-Client-ID': this.config.clientId
      },
      credentials: 'same-origin'
    })
    
    if (!response.ok) {
      throw new Error(`Pull failed: ${response.status} ${response.statusText}`)
    }
    
    return response.json()
  }
}