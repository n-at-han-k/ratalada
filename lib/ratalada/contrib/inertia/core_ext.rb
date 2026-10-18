# frozen_string_literal: true

# Three ActiveSupport extensions PropsResolver needs, since we don't load it.
class Object
  def try(method_name, ...) = respond_to?(method_name) ? public_send(method_name, ...) : nil

  def blank? = respond_to?(:empty?) ? !!empty? : !self

  def present? = !blank?
end
