// ConnectionManager handles WebSocket connections for real-time sync notifications
export class ConnectionManager {
  constructor(config) {
    this.config = config
    this.cable = null
    this.subscription = null
    this.isConnected = false
    this.listeners = {}
    this.reconnectTimer = null
    this.reconnectDelay = 1000
  }
  
  connect() {
    if (typeof window === 'undefined' || !window.WebSocket) {
      console.warn('WebSocket not available, falling back to polling')
      return
    }
    
    try {
      // Use ActionCable if available
      if (window.ActionCable) {
        this.cable = window.ActionCable.createConsumer()
        this.subscribe()
      } else {
        // Fallback to native WebSocket
        this.connectWebSocket()
      }
    } catch (error) {
      console.error('Failed to connect:', error)
      this.scheduleReconnect()
    }
  }
  
  disconnect() {
    if (this.reconnectTimer) {
      clearTimeout(this.reconnectTimer)
      this.reconnectTimer = null
    }
    
    if (this.subscription) {
      this.subscription.unsubscribe()
      this.subscription = null
    }
    
    if (this.cable) {
      this.cable.disconnect()
      this.cable = null
    }
    
    this.isConnected = false
  }
  
  subscribe() {
    if (!this.cable) return
    
    this.subscription = this.cable.subscriptions.create(
      {
        channel: 'Concorde::SyncChannel',
        client_id: this.config.clientId
      },
      {
        connected: () => {
          this.isConnected = true
          this.reconnectDelay = 1000
          this.emit('connected')
          
          // Request sync check on reconnect
          this.subscription.perform('request_sync', {
            client_id: this.config.clientId,
            last_sync_id: this.config.lastSyncId || 0
          })
        },
        
        disconnected: () => {
          this.isConnected = false
          this.emit('disconnected')
          this.scheduleReconnect()
        },
        
        received: (data) => {
          this.handleMessage(data)
        }
      }
    )
  }
  
  connectWebSocket() {
    const protocol = window.location.protocol === 'https:' ? 'wss:' : 'ws:'
    const wsUrl = `${protocol}//${window.location.host}/cable`
    
    const ws = new WebSocket(wsUrl)
    
    ws.onopen = () => {
      this.isConnected = true
      this.reconnectDelay = 1000
      this.emit('connected')
      
      // Send subscription message
      ws.send(JSON.stringify({
        command: 'subscribe',
        identifier: JSON.stringify({
          channel: 'Concorde::SyncChannel',
          client_id: this.config.clientId
        })
      }))
    }
    
    ws.onclose = () => {
      this.isConnected = false
      this.emit('disconnected')
      this.scheduleReconnect()
    }
    
    ws.onmessage = (event) => {
      try {
        const message = JSON.parse(event.data)
        if (message.type === 'ping') return
        
        if (message.message) {
          this.handleMessage(message.message)
        }
      } catch (error) {
        console.error('Failed to parse WebSocket message:', error)
      }
    }
    
    ws.onerror = (error) => {
      console.error('WebSocket error:', error)
      ws.close()
    }
    
    this.ws = ws
  }
  
  handleMessage(data) {
    switch (data.type) {
      case 'sync_available':
        this.emit('sync_available', data)
        break
        
      case 'sync_current':
        this.emit('sync_current', data)
        break
        
      case 'peer_update':
        this.emit('peer_update', data)
        break
        
      default:
        this.emit('message', data)
    }
  }
  
  scheduleReconnect() {
    if (this.reconnectTimer) return
    
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = null
      this.reconnectDelay = Math.min(this.reconnectDelay * 2, 30000)
      this.connect()
    }, this.reconnectDelay)
  }
  
  on(event, callback) {
    if (!this.listeners[event]) {
      this.listeners[event] = []
    }
    this.listeners[event].push(callback)
  }
  
  off(event, callback) {
    if (!this.listeners[event]) return
    
    const index = this.listeners[event].indexOf(callback)
    if (index > -1) {
      this.listeners[event].splice(index, 1)
    }
  }
  
  emit(event, data) {
    if (!this.listeners[event]) return
    
    this.listeners[event].forEach(callback => {
      try {
        callback(data)
      } catch (error) {
        console.error(`Error in ${event} listener:`, error)
      }
    })
  }
  
  // Notify server about local changes
  notifyPush() {
    if (!this.isConnected || !this.subscription) return
    
    this.subscription.perform('notify_push', {
      client_id: this.config.clientId,
      timestamp: new Date().toISOString()
    })
  }
}