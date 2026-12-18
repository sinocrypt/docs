# frozen_string_literal: true

# Speed workaround for lutaml-model 0.8.x: CachedTypeResolver#resolve only
# caches successful type resolutions (the block passed to fetch_or_store
# raises on failure, so nothing is stored). The mml gem's MathML models
# (Mml::CommonElements) declare ~360 attributes whose type is a bare symbol
# (:mi, :mrow, :mn, ...) registered only later in the mml context, so each
# mapping finalize fails to resolve them again, rebuilding the
# UnknownTypeError (with sorted available type names) every time — 66k
# failed resolutions in one compile of a formula-free document (~12 s).
#
# Cache the UnknownTypeError instance under the same cache key: the cached
# exception is re-raised unchanged (same class, same message).
#
# Loaded via RUBYOPT in generate.yml and build_all.sh.

require "lutaml/model"

module LutamlModelFailureCache
  def resolve(name, context, materialize: true)
    return @delegate.resolve(name, context, materialize: false) unless materialize

    key = type_cache_key(name, context)
    cached = @cache_backend.fetch_or_store(key) do
      begin
        @delegate.resolve(name, context)
      rescue Lutaml::Model::UnknownTypeError => e
        e
      end
    end
    raise cached if cached.is_a?(Lutaml::Model::UnknownTypeError)

    cached
  end
end

Lutaml::Model::CachedTypeResolver.prepend(LutamlModelFailureCache)
