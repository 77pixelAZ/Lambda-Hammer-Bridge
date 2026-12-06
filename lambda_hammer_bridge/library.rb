# encoding: UTF-8
# Libreria di entità e materiali (finestra HTML).

require 'json'

module Andrea
  module VmfExporter
    module Library
      module_function

      CACHE_DIR = File.join(ENV['APPDATA'].to_s.tr('\\', '/'), 'SketchUp', 'lambda_hammer_bridge_cache')

      # ---------------- gioco e materiali ----------------

      def game_dir
        Sketchup.read_default(PREFS, 'game_dir', '').to_s
      end

      def game
        dir = game_dir
        return nil if dir.empty? || !File.directory?(dir)
        @game = nil if @game && @game.dir != dir
        @game ||= SourceFS::Game.new(dir)
      end

      def set_game(dir)
        Sketchup.write_default(PREFS, 'game_dir', dir.to_s)
        @game = nil
        game
      end

      def cache_dir
        g = game
        name = g ? File.basename(File.dirname(g.dir)) + '_' + File.basename(g.dir) : 'nessun_gioco'
        File.join(CACHE_DIR, name.gsub(/[^A-Za-z0-9_\-]/, '_'))
      end

      def scale
        Sketchup.read_default(PREFS, 'scale', 1.0).to_f.nonzero? || 1.0
      end

      # Dimensioni della texture in texel di Source (salvate al momento della creazione),
      # altrimenti quelle dell'immagine.
      def texture_dims(mat)
        return nil unless mat && mat.texture
        d = mat.get_attribute(ATTR_DICT, 'tex_size')
        return d if d.is_a?(Array) && d.size == 2 && d.all? { |x| x.to_i > 0 }
        [mat.texture.image_width, mat.texture.image_height]
      end

      # Applica a un materiale la texture del gioco. Restituisce true se riuscito.
      def apply_game_texture(mat, path, g = game)
        return false unless g
        info = g.texture_png(path, cache_dir) rescue nil
        return false unless info
        mat.texture = info[:png]
        return false unless mat.texture
        s = scale
        mat.texture.size = [info[:width] * 0.25 / s, info[:height] * 0.25 / s]
        mat.set_attribute(ATTR_DICT, 'tex_size', [info[:width], info[:height]])
        true
      end

      def material(path)
        model = Sketchup.active_model
        key = path.to_s.downcase.tr('\\', '/')
        mat = model.materials.find { |m| m.name.downcase == key || m.display_name.to_s.downcase == key }
        return mat if mat && mat.texture
        mat ||= model.materials.add(key)
        unless apply_game_texture(mat, key)
          h = key.hash.abs
          mat.color = Sketchup::Color.new(70 + h % 160, 70 + (h / 160) % 160, 70 + (h / 25_600) % 160)
          mat.alpha = 0.5 if key.start_with?('tools/')
        end
        mat
      end

      def search(query, limit = 300)
        words = query.to_s.downcase.split
        list = COMMON_MATERIALS.dup
        g = game
        list.concat(g.material_list) if g
        list.uniq!
        list = list.select { |m| words.all? { |w| m.include?(w) } } unless words.empty?
        [list.first(limit), list.size]
      end

      def preview(path)
        g = game
        return nil unless g
        info = g.texture_png(path, cache_dir) rescue nil
        return nil unless info
        { 'src' => 'data:image/png;base64,' + [File.binread(info[:png])].pack('m0'),
          'size' => "#{info[:width]}×#{info[:height]}" }
      end

      # Miniatura per la griglia: indirizzo file:// del PNG in cache e dimensioni originali.
      def thumb(path)
        g = game
        return { 'path' => path, 'reason' => VmfExporter.tr('nessun gioco', 'no game') } unless g
        info = g.texture_png(path, cache_dir) rescue nil
        return { 'path' => path, 'reason' => VmfExporter.tr('nessuna texture', 'no texture') } unless info
        url = 'file:///' + info[:png].tr('\\', '/').sub(%r{\A/+}, '').gsub(/[ #%?]/) { |c| format('%%%02X', c.ord) }
        { 'path' => path, 'src' => url, 'w' => info[:width], 'h' => info[:height] }
      end

      # Quante facce usano ciascun materiale nel modello (nome in minuscolo => facce),
      # più il materiale corrente. I materiali dei segnaposto delle entità sono esclusi.
      def usage
        model = Sketchup.active_model
        counts = Hash.new(0)
        count = lambda do |ents, mult|
          ents.each do |e|
            next unless e.is_a?(Sketchup::Face)
            m = e.material || e.back_material
            counts[m.name.downcase] += mult if m && !m.name.start_with?('Entità ')
          end
        end
        count.call(model.entities, 1)
        model.definitions.each do |d|
          n = d.instances.size
          count.call(d.entities, n) if n > 0 && !d.image?
        end
        cur = model.materials.current
        { 'used' => counts, 'current' => cur ? cur.name.downcase : '' }
      end

      def ui_prefs
        # SU2017 fa "eval" delle stringhe salvate: il JSON (con virgolette) lo rompe,
        # quindi lo conservo in Base64 (solo lettere, cifre, + / =).
        raw = Sketchup.read_default(PREFS, 'library_ui64', '').to_s
        raw.empty? ? {} : JSON.parse(raw.unpack('m0').first.to_s.force_encoding('UTF-8'))
      rescue StandardError, ScriptError
        {}
      end

      def pick_material(path)
        model = Sketchup.active_model
        model.start_operation(VmfExporter.tr('Materiale Source', 'Source material'), true)
        mat = material(path)
        model.commit_operation
        model.materials.current = mat
        Sketchup.send_action('selectPaintTool:')
        mat
      end

      # ---------------- entità ----------------

      def find_entity(classname)
        ENTITY_CATALOG.each { |_, list| list.each { |e| return e if e[0] == classname } }
        nil
      end

      def kv_text(kv)
        kv.map { |k, v| "#{k}=#{v}" }.join('; ')
      end

      def shape_material(model, light)
        name = light ? 'Entità luce' : 'Entità Hammer'
        m = model.materials[name] || model.materials.add(name)
        m.color = light ? Sketchup::Color.new(250, 210, 60) : Sketchup::Color.new(60, 200, 90)
        m
      end

      def add_box(ents, min, max)
        pts = [[min[0], min[1], min[2]], [max[0], min[1], min[2]], [max[0], max[1], min[2]], [min[0], max[1], min[2]]]
        f = ents.add_face(pts)
        f.reverse! if f.normal.z > 0
        f.pushpull(-(max[2] - min[2]))
      end

      def add_octahedron(ents, c, r)
        top = [c[0], c[1], c[2] + r]
        bot = [c[0], c[1], c[2] - r]
        ring = [[r, 0], [0, r], [-r, 0], [0, -r]].map { |x, y| [c[0] + x, c[1] + y, c[2]] }
        4.times do |i|
          a = ring[i]
          b = ring[(i + 1) % 4]
          ents.add_face(a, b, top)
          ents.add_face(b, a, bot)
        end
      end

      def add_arrow(ents, from, len)
        tip = [from[0] + len, from[1], from[2]]
        ents.add_line(from, tip)
        ents.add_line(tip, [tip[0] - len * 0.25, tip[1] + len * 0.15, tip[2]])
        ents.add_line(tip, [tip[0] - len * 0.25, tip[1] - len * 0.15, tip[2]])
      end

      def build_shape(model, d, shape)
        s = 1.0 / scale
        e = d.entities
        case shape
        when :player, :npc
          add_box(e, [-16 * s, -16 * s, 0], [16 * s, 16 * s, 72 * s])
          add_arrow(e, [0, 0, 36 * s], 32 * s)
        when :light
          add_octahedron(e, [0, 0, 0], 8 * s)
        when :sun
          add_octahedron(e, [0, 0, 0], 12 * s)
          add_arrow(e, [0, 0, 0], 32 * s)
        when :spot
          r = 10 * s
          base = (0...8).map { |i| a = i * Math::PI / 4; [24 * s, Math.cos(a) * r, Math.sin(a) * r] }
          8.times { |i| e.add_face([0, 0, 0], base[i], base[(i + 1) % 8]) }
          e.add_face(base.reverse)
        when :prop
          add_box(e, [-8 * s, -8 * s, 0], [8 * s, 8 * s, 32 * s])
          add_arrow(e, [0, 0, 16 * s], 20 * s)
        when :sound
          add_octahedron(e, [0, 0, 0], 6 * s)
          e.add_circle([0, 0, 0], [0, 0, 1], 12 * s, 16)
        when :small
          add_box(e, [-4 * s, -4 * s, -4 * s], [4 * s, 4 * s, 4 * s])
          add_arrow(e, [0, 0, 0], 12 * s)
        else
          add_box(e, [-8 * s, -8 * s, -8 * s], [8 * s, 8 * s, 8 * s])
          add_arrow(e, [0, 0, 0], 16 * s)
        end
        mat = shape_material(model, [:light, :spot, :sun].include?(shape))
        e.grep(Sketchup::Face).each { |f| f.material = mat; f.back_material = mat }
      end

      def entity_definition(classname)
        model = Sketchup.active_model
        name = "ENT.#{classname}"
        d = model.definitions[name]
        return d if d && d.entities.length > 0 && d.get_attribute(ATTR_DICT, 'library')
        info = find_entity(classname)
        d ||= model.definitions.add(name)
        d.entities.clear!
        build_shape(model, d, info ? info[2] : :cube)
        d.description = info ? VmfExporter.entity_label(classname, info[1]) : classname
        d.set_attribute(ATTR_DICT, 'library', true)
        d.set_attribute(ATTR_DICT, 'keyvalues', kv_text(info ? info[3] : {}))
        d
      end

      def place_entity(classname)
        model = Sketchup.active_model
        model.start_operation(VmfExporter.tr('Entità Source', 'Source entity'), true)
        d = entity_definition(classname)
        model.commit_operation
        model.place_component(d)
      end

      def apply_brush_entity(classname)
        model = Sketchup.active_model
        sel = model.selection.to_a.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
        if sel.empty?
          return VmfExporter.tr('Seleziona prima uno o più gruppi (i brush dell\'entità).',
                                'First select one or more groups (the brushes of the entity).')
        end
        info = BRUSH_CATALOG.find { |b| b[0] == classname }
        model.start_operation(VmfExporter.tr('Entità ', 'Entity ') + classname, true)
        mat = info && info[3] ? material(info[3]) : nil
        sel.each do |g|
          g.name = "ENT.#{classname}"
          g.set_attribute(ATTR_DICT, 'classname', classname)
          g.set_attribute(ATTR_DICT, 'type', 'brush')
          g.set_attribute(ATTR_DICT, 'keyvalues', kv_text(info ? info[2] : {}))
          g.delete_attribute(ATTR_DICT, 'kv_pairs')
          next unless mat
          paint = lambda do |ents|
            ents.each do |x|
              if x.is_a?(Sketchup::Face) then x.material = mat
              elsif x.is_a?(Sketchup::Group) then paint.call(x.entities)
              end
            end
          end
          paint.call(g.is_a?(Sketchup::Group) ? g.entities : g.definition.entities)
        end
        model.commit_operation
        VmfExporter.tr("#{sel.size} oggetti trasformati in #{classname}.", "#{sel.size} objects turned into #{classname}.")
      end

      # ---------------- finestra ----------------

      def show
        if @dialog && @dialog.visible?
          @dialog.bring_to_front
          return
        end
        @dialog = UI::HtmlDialog.new(:dialog_title => VmfExporter.tr('Libreria Source: entità e materiali',
                                                                       'Source library: entities and materials'),
                                     :preferences_key => 'Andrea_VmfLibrary2', :scrollable => false,
                                     :resizable => true, :width => 1000, :height => 720,
                                     :min_width => 520, :min_height => 360,
                                     :style => UI::HtmlDialog::STYLE_DIALOG)
        # da file (non set_html) così la pagina può mostrare i PNG della cache con file://
        @dialog.set_file(File.join(File.dirname(__FILE__), 'library.html'))
        register_callbacks(@dialog)
        dlg = @dialog
        @dialog.set_on_closed { @dialog = nil if @dialog.equal?(dlg) }
        @dialog.show
      end

      def js(fn, data)
        # Ruby 2.2: JSON.generate accetta solo oggetti e array, quindi avvolgo il valore
        @dialog.execute_script("App.#{fn}(#{JSON.generate([data])[1..-2]})") if @dialog
      end

      def register_callbacks(dlg)
        dlg.add_action_callback('ready') do |_, _|
          games = SourceFS.find_games.map { |g| { 'name' => g[:name], 'dir' => g[:dir] } } rescue []
          js('init', 'lang' => VmfExporter.lang,
                     'entities' => ENTITY_CATALOG.map { |cat, l|
                       [VmfExporter.category_label(cat), l.map { |c, label, _, _| [c, VmfExporter.entity_label(c, label)] }]
                     },
                     'brushes' => BRUSH_CATALOG.map { |c, label, _, _| [c, VmfExporter.entity_label(c, label)] },
                     'games' => games, 'game' => game_dir, 'prefs' => ui_prefs)
        end
        dlg.add_action_callback('savePrefs') do |_, json|
          Sketchup.write_default(PREFS, 'library_ui64', [json.to_s].pack('m0')) if json.to_s.start_with?('{')
        end
        dlg.add_action_callback('usage') { |_, _| js('usage', usage) }
        dlg.add_action_callback('place') { |_, cls| place_entity(cls.to_s) }
        dlg.add_action_callback('brush') { |_, cls| js('status', apply_brush_entity(cls.to_s)) }
        dlg.add_action_callback('setGame') do |_, dir|
          begin
            g = set_game(dir.to_s)
            js('status', g ? VmfExporter.tr("Gioco caricato: #{g.material_list.size} materiali.", "Game loaded: #{g.material_list.size} materials.") :
                                 VmfExporter.tr('Nessun gioco selezionato.', 'No game selected.'))
          rescue StandardError => e
            js('status', VmfExporter.tr('Errore nel leggere il gioco: ', 'Error reading the game: ') + e.message)
          end
        end
        dlg.add_action_callback('search') do |_, q|
          list, total = search(q.to_s)
          js('results', { 'list' => list, 'total' => total }.merge(usage))
        end
        dlg.add_action_callback('pick') do |_, path|
          mat = pick_material(path.to_s)
          js('status', if mat.texture
                        VmfExporter.tr("Materiale \"#{path}\" pronto con la sua texture: clicca sulle facce.",
                                       "Material \"#{path}\" ready with its texture: click on the faces.")
                      else
                        VmfExporter.tr("Materiale \"#{path}\" creato senza texture (gioco non trovato): clicca sulle facce.",
                                       "Material \"#{path}\" created without a texture (game not found): click on the faces.")
                      end)
          js('usage', usage)
        end
        dlg.add_action_callback('thumb') do |_, path|
          r = begin
            thumb(path.to_s)
          rescue StandardError => e
            { 'path' => path.to_s, 'reason' => e.message }
          end
          js('thumb', r)
        end
        dlg.add_action_callback('preview') do |_, path|
          p = preview(path.to_s) rescue nil
          js('preview', p || { 'src' => '', 'size' => VmfExporter.tr('anteprima non disponibile', 'preview not available') })
        end
      end
    end
  end
end
