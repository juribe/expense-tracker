# frozen_string_literal: true

# A confirmed membership payment is the only source of the Meta Purchase
# event. The payment engine publishes after commit, and the recorder uses the
# purchase id as the deduplication key so repeated webhooks or verification
# polls cannot create a second event.
PaymentEngine.on(:payment_approved) do |event|
  MetaPixel::Recorder.purchase(event[:purchase_id])
end
