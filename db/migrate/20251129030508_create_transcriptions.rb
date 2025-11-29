class CreateTranscriptions < ActiveRecord::Migration[7.0]
  def change
    create_table :transcriptions do |t|
      t.text :raw_text
      t.text :summary
      t.string :audio_filename
      t.string :status, default: 'pending'
      t.timestamps
    end
  end
end
