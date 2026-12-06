# encoding: UTF-8
# Lettura dei file .fgd dei giochi Source installati, per sapere quali chiavi
# (keyvalues) esistono per ogni classe di entità.
#
# Perché serve: Hammer di Team Fortress 2 a 64 bit si chiude di colpo con
# "Map > Check for problems" se un'entità ha una chiave che il suo FGD non prevede
# (per esempio "angles" su una "light"). L'esportatore usa questo modulo per non
# scrivere chiavi inesistenti e per avvisare di quelle aggiunte a mano.
# Nessuna dipendenza dalle API di SketchUp.

module Andrea
  module VmfExporter
    module Fgd
      module_function

      # Chiavi che Hammer accetta su ogni entità anche se l'FGD non le elenca.
      ALWAYS = %w(classname origin id hammerid).freeze

      # Classi note senza "angles" (usate solo se non si trova nessun FGD).
      NO_ANGLES = %w(light ambient_generic env_soundscape env_fog_controller
                     env_tonemap_controller info_target logic_auto logic_relay
                     logic_timer logic_case logic_branch math_counter game_text
                     point_template filter_activator_name).freeze

      # { 'classe' => { :bases => [...], :keys => Set di chiavi minuscole } }
      def classes
        @classes ||= load_all
      end

      def reset
        @classes = nil
      end

      # true / false se la classe è nota, nil se nessun FGD la descrive.
      def key?(classname, key)
        cls = classname.to_s.downcase
        k = key.to_s.downcase
        return true if ALWAYS.include?(k)
        return nil unless classes.key?(cls)
        collect_keys(cls, {}).include?(k)
      end

      # Va scritta la chiave "angles" per questa classe?
      def angles?(classname)
        r = key?(classname, 'angles')
        r.nil? ? !NO_ANGLES.include?(classname.to_s.downcase) : r
      end

      # Chiavi di "keyvalues" che l'FGD della classe non prevede.
      def unknown_keys(classname, keyvalues)
        (keyvalues || {}).keys.select { |k| key?(classname, k) == false }
      end

      def collect_keys(cls, seen)
        return [] if seen[cls]
        seen[cls] = true
        c = classes[cls]
        return [] unless c
        keys = c[:keys].dup
        c[:bases].each do |b|
          keys.concat(collect_keys(classes.key?('@' + b) ? '@' + b : b, seen))
        end
        keys
      end

      def fgd_files
        files = []
        begin
          SourceFS.steam_roots.each do |lib|
            files.concat(Dir.glob(File.join(lib, 'steamapps', 'common', '*', 'bin', '*.fgd')))
          end
        rescue StandardError
          nil
        end
        files.uniq { |f| f.downcase }
      end

      def load_all
        out = {}
        fgd_files.each do |f|
          begin
            parse(File.binread(f)).each do |name, c|
              if out[name]
                out[name][:bases] |= c[:bases]
                out[name][:keys] |= c[:keys]
              else
                out[name] = c
              end
            end
          rescue StandardError
            next
          end
        end
        out
      end

      # Analizza il testo di un FGD e restituisce { nome => { :bases, :keys } }.
      def parse(text)
        text = text.dup.force_encoding('BINARY')
        # via i commenti (fuori dalle stringhe), poi svuoto le stringhe:
        # possono contenere [ ] ( ) = che confonderebbero la lettura.
        text = text.gsub(%r{("(?:[^"\\]|\\.)*")|//[^\n]*}) { Regexp.last_match(1) || '' }
        text = text.gsub(/"(?:[^"\\]|\\.)*"/, '""')
        result = {}
        pos = 0
        while (m = /@(\w+)Class\b/i.match(text, pos))
          eq = text.index('=', m.end(0))
          break unless eq
          header = text[m.end(0)...eq]
          nm = /\s*([\w.-]+)/.match(text, eq + 1)
          name = nm && nm.begin(0) == eq + 1 ? nm[1] : nil
          open = text.index('[', eq)
          unless name && open
            pos = m.end(0)
            next
          end
          # corpo della classe: solo il testo a profondità 1 (salto le liste
          # di scelte/flag tra parentesi quadre annidate)
          depth = 1
          body = ''
          i = open + 1
          loop do
            j = text.index(/[\[\]]/, i)
            unless j
              i = text.size
              break
            end
            body << text[i...j] if depth == 1
            depth += text[j] == '[' ? 1 : -1
            i = j + 1
            break if depth.zero?
          end
          bases = (header[/\bbase\s*\(([^)]*)\)/i, 1] || '').split(',').map { |b| b.strip.downcase }.reject(&:empty?)
          keys = body.scan(/^\s*(\w+)\s*\(/).flatten.map(&:downcase)
          keys -= %w(input output)
          # le classi base (@BaseClass) hanno un nome a parte: "Light" (base) e
          # "light" (entità) sono due cose diverse
          id = m[1].casecmp('base').zero? ? '@' + name.downcase : name.downcase
          result[id] = { :bases => bases, :keys => keys.uniq }
          pos = i + 1
        end
        result
      end
    end
  end
end
