Concorde::Engine.routes.draw do
  scope :sync do
    get :pull, to: 'sync#pull'
    post :push, to: 'sync#push'
  end
  
  # Optional demo/admin routes (can be disabled via config)
  resources :mutations, only: [:index] do
    collection do
      get :stats
    end
  end
  
  root to: 'demo#index'
end
