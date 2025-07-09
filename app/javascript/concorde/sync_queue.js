// SyncQueue manages pending mutations to be synced with the server
export default class SyncQueue {
  constructor(localStore) {
    this.localStore = localStore
    this.db = null
  }
  
  async initialize(db) {
    this.db = db || this.localStore.db
  }
  
  async addMutation(mutation) {
    const mutationRecord = {
      ...mutation,
      clientMutationId: this.generateMutationId(),
      createdAt: new Date().toISOString(),
      status: 'pending',
      attempts: 0
    }
    
    const tx = this.db.transaction(['mutations'], 'readwrite')
    const store = tx.objectStore('mutations')
    const request = store.add(mutationRecord)
    
    return new Promise((resolve, reject) => {
      request.onsuccess = () => {
        mutationRecord._id = request.result
        resolve(mutationRecord)
      }
      request.onerror = () => reject(request.error)
    })
  }
  
  async getPendingMutations() {
    const tx = this.db.transaction(['mutations'], 'readonly')
    const store = tx.objectStore('mutations')
    const index = store.index('status')
    const request = index.getAll('pending')
    
    return new Promise((resolve, reject) => {
      request.onsuccess = () => resolve(request.result)
      request.onerror = () => reject(request.error)
    })
  }
  
  async markMutationSent(mutationId) {
    const tx = this.db.transaction(['mutations'], 'readwrite')
    const store = tx.objectStore('mutations')
    const request = store.get(mutationId)
    
    return new Promise((resolve, reject) => {
      request.onsuccess = () => {
        const mutation = request.result
        if (mutation) {
          mutation.status = 'sent'
          mutation.sentAt = new Date().toISOString()
          store.put(mutation)
        }
      }
      tx.oncomplete = () => resolve()
      tx.onerror = () => reject(tx.error)
    })
  }
  
  async markMutationCompleted(mutationId, serverResponse) {
    const tx = this.db.transaction(['mutations'], 'readwrite')
    const store = tx.objectStore('mutations')
    const request = store.get(mutationId)
    
    return new Promise((resolve, reject) => {
      request.onsuccess = () => {
        const mutation = request.result
        if (mutation) {
          mutation.status = 'completed'
          mutation.completedAt = new Date().toISOString()
          mutation.serverResponse = serverResponse
          store.put(mutation)
        }
      }
      tx.oncomplete = () => resolve()
      tx.onerror = () => reject(tx.error)
    })
  }
  
  async markMutationFailed(mutationId, error) {
    const tx = this.db.transaction(['mutations'], 'readwrite')
    const store = tx.objectStore('mutations')
    const request = store.get(mutationId)
    
    return new Promise((resolve, reject) => {
      request.onsuccess = () => {
        const mutation = request.result
        if (mutation) {
          mutation.status = 'failed'
          mutation.failedAt = new Date().toISOString()
          mutation.error = error
          mutation.attempts += 1
          
          // Retry logic - mark as pending again if under retry limit
          if (mutation.attempts < 3) {
            mutation.status = 'pending'
            mutation.retryAfter = new Date(Date.now() + Math.pow(2, mutation.attempts) * 1000).toISOString()
          }
          
          store.put(mutation)
        }
      }
      tx.oncomplete = () => resolve()
      tx.onerror = () => reject(tx.error)
    })
  }
  
  async getPendingCount() {
    const mutations = await this.getPendingMutations()
    return mutations.length
  }
  
  async clearCompleted() {
    const tx = this.db.transaction(['mutations'], 'readwrite')
    const store = tx.objectStore('mutations')
    const index = store.index('status')
    const request = index.openCursor(IDBKeyRange.only('completed'))
    
    return new Promise((resolve, reject) => {
      request.onsuccess = (event) => {
        const cursor = event.target.result
        if (cursor) {
          cursor.delete()
          cursor.continue()
        }
      }
      tx.oncomplete = () => resolve()
      tx.onerror = () => reject(tx.error)
    })
  }
  
  generateMutationId() {
    return `mut_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`
  }
}