# frozen_string_literal: true

module MetaPixel
  # MetaPixel::Delivery
  # Claims pending events atomically so a reload, a second tab or a repeated
  # checkout poll cannot send the same conversion twice.
  class Delivery
    MAX_EVENTS = 10

    def initialize(user:, session:)
      @user = user
      @session = session
    end

    def pending_events
      ids = session_event_ids
      return [] if user.nil? && ids.empty?

      scope = MetaPixelEvent.pending
      scope = filter_by_owner(scope, ids)
      scope.order(:created_at, :id).limit(MAX_EVENTS).to_a
    end

    def claim_pending_events
      events = pending_events
      claimed = events.select { |event| claim(event) }
      remove_session_ids(claimed.map(&:id))
      claimed
    end

    def claim_event(event)
      return unless event
      return unless claim(event)

      remove_session_ids([ event.id ])
      event
    end

    private

    attr_reader :user, :session

    def filter_by_owner(scope, ids)
      return scope.where(id: ids) if user.nil?

      if ids.any?
        scope.where("user_id = :user_id OR id IN (:ids)", user_id: user.id, ids: ids)
      else
        scope.where(user_id: user.id)
      end
    end

    def claim(event)
      MetaPixelEvent
        .where(id: event.id, delivered_at: nil)
        .update_all(delivered_at: Time.current, updated_at: Time.current) == 1
    end

    def session_event_ids
      Array(session[:meta_pixel_event_ids]).compact
    end

    def remove_session_ids(claimed_ids)
      remaining = session_event_ids - claimed_ids
      if remaining.any?
        session[:meta_pixel_event_ids] = remaining
      else
        session.delete(:meta_pixel_event_ids)
        session.delete(:meta_pixel_event_owner_id)
      end
    end
  end
end
