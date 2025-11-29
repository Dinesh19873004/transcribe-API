Rails.application.routes.draw do
  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Defines the root path route ("/")
  # root "articles#index"
  get '/transcribe', to: 'transcriptions#transcribe'
  post '/transcriptions', to: 'transcriptions#create'
  get '/summary/:id', to: 'transcriptions#summary'
end
