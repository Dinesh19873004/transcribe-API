# RSpec Tests for Transcription API

## Running Tests

### Run all tests
```bash
bundle exec rspec
```

### Run specific test file
```bash
bundle exec rspec spec/controllers/transcriptions_controller_spec.rb
```

### Run with detailed output
```bash
bundle exec rspec --format documentation
```

### Run specific test
```bash
bundle exec rspec spec/controllers/transcriptions_controller_spec.rb:10
```

## Test Coverage

### TranscriptionsController Tests

1. **GET #transcribe**
   - ✅ Returns successful response

2. **POST #create**
   - ✅ Creates transcription with client transcript only
   - ✅ Creates transcription with audio file
   - ✅ Includes summary in response
   - ✅ Handles summarization errors gracefully

3. **GET #summary**
   - ✅ Returns summary for valid transcription
   - ✅ Returns error when transcription has no text

4. **Private Methods**
   - ✅ `summarize_with_openapi` - Tests Ollama integration
   - ✅ `summarize_with_openapi` - Tests fallback to extractive summary
   - ✅ `summarize_with_openapi` - Tests short text handling
   - ✅ `transcribe_with_huggingface` - Tests empty return and logging

## Test Dependencies

- `rspec-rails` - RSpec testing framework for Rails
- `factory_bot_rails` - Fixtures replacement
- `faker` - Fake data generation
- `webmock` - HTTP request stubbing

## Adding New Tests

1. Create spec file in `spec/controllers/` or appropriate directory
2. Follow existing test patterns
3. Use `let` for test data
4. Use `before` blocks for setup
5. Stub external API calls with `webmock`

## Example Test Structure

```ruby
RSpec.describe MyController, type: :controller do
  describe "GET #index" do
    it "returns successful response" do
      get :index
      expect(response).to be_successful
    end
  end
end
```
