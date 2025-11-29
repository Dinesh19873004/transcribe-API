class Transcription < ApplicationRecord
    validates :raw_text, length: { maximum: 1_000_000 }, allow_nil: true
end