# encoding: UTF-8
# Importa un file .vmf di Hammer nel modello SketchUp attivo.
#   - ogni brush diventa un gruppo chiuso (ricostruito dai piani)
#   - i gruppi di Hammer diventano gruppi annidati, i visgroup diventano livelli
#   - le entità punto diventano componenti "ENT.classe" con tutte le proprietà salvate
#   - le entità brush diventano gruppi "ENT.classe" che contengono i loro brush
# Le proprietà vengono conservate, così un nuovo export ricrea la stessa mappa.

module Andrea
  module VmfExporter
    TEXTURE_EXTS = %w(png jpg jpeg tga bmp tif tiff).freeze
    SKIP_KEYS = %w(id classname hammerid).freeze

    class Importer
      attr_reader :stats, :warnings

      # opts: :scale (unità Hammer per pollice), :texture_dir (cartella o ''), :import_hidden
      def initialize(model, opts)
        @model = model
        @opts = opts
        @scale = opts[:scale].to_f
        @warnings = []
        @stats = { :solids => 0, :entities => 0, :failed => 0, :displacements => 0,
                   :materials => 0, :textures => 0 }
        @materials = {}
        @layers = {}
        @hgroups = {}
        @markers = {}
      end

      def run(path)
        text = File.open(path, 'rb') { |f| f.read }
        text.force_encoding('UTF-8')
        text = text.encode('UTF-8', 'ISO-8859-1') unless text.valid_encoding?
        root = VmfParser.parse(text)
        world = root.child('world')
        raise VmfExporter.tr('Il file non contiene un blocco "world": non sembra un VMF valido.',
                               'The file has no "world" block: it does not look like a valid VMF.') unless world

        @ents = @model.active_entities
        read_visgroups(root.child('visgroups'), nil)
        read_groups(world)

        sky = world['skyname']
        @model.set_attribute(ATTR_DICT, 'skyname', sky) if sky && !sky.empty?

        world.all('solid').each { |s| import_solid(s, nil, false) }
        world.all('hidden').each { |h| h.all('solid').each { |s| import_solid(s, nil, true) } }

        root.all('entity').each { |e| import_entity(e, false) }
        root.all('hidden').each { |h| h.all('entity').each { |e| import_entity(e, true) } }

        if @stats[:displacements] > 0
          @warnings << VmfExporter.tr("#{@stats[:displacements]} displacement importati come facce piatte " \
                                      '(le deformazioni non sono supportate e andrebbero perse in un nuovo export).',
                                      "#{@stats[:displacements]} displacements imported as flat faces " \
                                      '(deformations are not supported and would be lost on a new export).')
        end
        self
      end

      private

      def to_su(p)
        Geom::Point3d.new(p[0] / @scale, p[1] / @scale, p[2] / @scale)
      end

      # ---- visgroup -> livelli ----
      def read_visgroups(node, prefix)
        return unless node
        node.all('visgroup').each do |vg|
          name = vg['name'].to_s
          name = "#{prefix} / #{name}" if prefix
          @layers[vg['visgroupid'].to_s] = name
          read_visgroups(vg, name)
        end
      end

      def layer_for(node)
        ed = node.child('editor')
        return nil unless ed
        id = ed['visgroupid']
        name = id && @layers[id.to_s]
        return nil unless name
        @model.layers[name] || @model.layers.add(name)
      end

      # ---- gruppi di Hammer -> gruppi SketchUp annidati ----
      def read_groups(world)
        @group_parent = {}
        world.all('group').each do |g|
          ed = g.child('editor')
          @group_parent[g['id'].to_s] = ed && ed['groupid'] ? ed['groupid'].to_s : nil
        end
      end

      def entities_for_group(id, depth = 0)
        return @ents if id.nil? || !@group_parent.key?(id) || depth > 64
        return @hgroups[id].entities if @hgroups[id]
        parent_ents = entities_for_group(@group_parent[id], depth + 1)
        g = parent_ents.add_group
        g.name = "Gruppo #{id}"
        @hgroups[id] = g
        g.entities
      end

      # ---- materiali ----
      def material_for(name)
        key = name.to_s.downcase
        return @materials[key] if @materials.key?(key)

        mat = @model.materials.find { |m| m.name.downcase == key || m.display_name.to_s.downcase == key }
        unless mat
          mat = @model.materials.add(key)
          h = key.hash.abs
          mat.color = Sketchup::Color.new(70 + h % 160, 70 + (h / 160) % 160, 70 + (h / 25_600) % 160)
          mat.alpha = 0.5 if key.start_with?('tools/')
          @stats[:materials] += 1
          file = find_texture(key)
          if file.nil? && @opts[:game]
            @stats[:textures] += 1 if (Library.apply_game_texture(mat, key, @opts[:game]) rescue false)
          end
          if file
            begin
              mat.texture = file
              if mat.texture
                # 1 pixel = 0,25 unità Hammer, come la scala predefinita di Hammer
                mat.texture.size = [mat.texture.image_width * 0.25 / @scale,
                                    mat.texture.image_height * 0.25 / @scale]
                @stats[:textures] += 1
              end
            rescue StandardError
              nil
            end
          end
        end
        @materials[key] = mat
      end

      def find_texture(key)
        dir = @opts[:texture_dir].to_s
        return nil if dir.empty? || !File.directory?(dir)
        candidates = [key, File.basename(key)]
        candidates.each do |c|
          TEXTURE_EXTS.each do |ext|
            [ext, ext.upcase].each do |e|
              f = File.join(dir, "#{c}.#{e}")
              return f if File.file?(f)
            end
          end
        end
        nil
      end

      # ---- brush ----
      def import_solid(node, target_ents, hidden)
        sides = node.all('side')
        planes = sides.map { |s| (pts = VmfParser.parse_plane(s['plane'])) && Geo.plane_from_points(pts) }
        polys = Geo.brush_polygons(planes)
        if polys.size < 4
          @stats[:failed] += 1
          @warnings << VmfExporter.tr("Brush #{node['id']}: piani non validi, saltato.", "Brush #{node['id']}: invalid planes, skipped.")
          return nil
        end

        ents = target_ents
        if ents.nil?
          ed = node.child('editor')
          ents = entities_for_group(ed && ed['groupid'] ? ed['groupid'].to_s : nil)
        end

        g = ents.add_group
        polys.each do |poly, i|
          side = sides[i]
          face = begin
            g.entities.add_face(poly.map { |p| to_su(p) })
          rescue StandardError
            nil
          end
          next unless face
          n = planes[i][0]
          face.reverse! if face.normal.dot(Geom::Vector3d.new(*n)) < 0
          @stats[:displacements] += 1 if side.child('dispinfo')
          apply_material(face, side, poly)
        end

        if g.entities.grep(Sketchup::Face).size < 4
          g.erase!
          @stats[:failed] += 1
          @warnings << VmfExporter.tr("Brush #{node['id']}: SketchUp non è riuscito a creare le facce, saltato.",
                                      "Brush #{node['id']}: SketchUp could not create the faces, skipped.")
          return nil
        end
        layer = layer_for(node)
        g.layer = layer if layer
        g.hidden = true if hidden
        @stats[:solids] += 1
        g
      end

      def apply_material(face, side, poly)
        name = side['material']
        return if name.nil? || name.empty?
        mat = material_for(name)
        face.material = mat
        tex = mat.texture
        return unless tex

        ua = VmfParser.parse_axis(side['uaxis'])
        va = VmfParser.parse_axis(side['vaxis'])
        return unless ua && va
        tri = Geo.best_triangle_indices(poly)
        return unless tri
        pts = []
        tri.each do |k|
          p = poly[k]
          dims = Library.texture_dims(mat)
          u, v = Geo.hammer_uv(p, ua, va, dims[0], dims[1])
          pts << to_su(p)
          pts << Geom::Point3d.new(u, v, 1)
        end
        face.position_material(mat, pts, true)
      rescue StandardError
        nil
      end

      # ---- entità ----
      def entity_pairs(node)
        node.props.reject { |k, _| SKIP_KEYS.include?(k.downcase) }
      end

      def store_entity_attributes(inst, classname, pairs, node, type)
        inst.set_attribute(ATTR_DICT, 'classname', classname)
        inst.set_attribute(ATTR_DICT, 'type', type)
        inst.set_attribute(ATTR_DICT, 'kv_pairs', pairs.flatten)
        conn = node.child('connections')
        inst.set_attribute(ATTR_DICT, 'connections', conn.props.flatten) if conn && !conn.props.empty?
      end

      def import_entity(node, hidden)
        classname = node['classname'].to_s
        return if classname.empty?
        solids = node.all('solid') + node.all('hidden').map { |h| h.all('solid') }.flatten
        layer = layer_for(node)

        if !solids.empty?
          g = @ents.add_group
          g.name = "ENT.#{classname}"
          solids.each { |s| import_solid(s, g.entities, false) }
          if g.entities.length == 0
            g.erase!
            return
          end
          store_entity_attributes(g, classname, entity_pairs(node), node, 'brush')
          g.layer = layer if layer
          g.hidden = true if hidden
        else
          origin = VmfParser.parse_vec(node['origin'], [0, 0, 0])
          angles = VmfParser.parse_vec(node['angles'], [0, 0, 0])
          f, l, u = Geo.axes_from_angles(angles)
          tr = Geom::Transformation.axes(to_su(origin), Geom::Vector3d.new(*f),
                                         Geom::Vector3d.new(*l), Geom::Vector3d.new(*u))
          inst = @ents.add_instance(marker(classname), tr)
          pairs = entity_pairs(node).reject { |k, _| %w(origin angles).include?(k.downcase) }
          store_entity_attributes(inst, classname, pairs, node, 'point')
          inst.layer = layer if layer
          inst.hidden = true if hidden
        end
        @stats[:entities] += 1
      end

      # Componente segnaposto per le entità punto: un cubo di 16 unità con una
      # linea che indica la direzione "avanti".
      def marker(classname)
        name = "ENT.#{classname}"
        return @markers[name] if @markers[name]
        d = @model.definitions[name]
        unless d
          d = @model.definitions.add(name)
          s = 8.0 / @scale
          pts = [[-s, -s, -s], [s, -s, -s], [s, s, -s], [-s, s, -s]]
          face = d.entities.add_face(pts)
          face.reverse! if face.normal.z > 0
          face.pushpull(-2 * s)
          d.entities.add_line([0, 0, 0], [3 * s, 0, 0])
          mat = @model.materials['Entità Hammer'] || @model.materials.add('Entità Hammer')
          mat.color = Sketchup::Color.new(60, 200, 90)
          d.entities.grep(Sketchup::Face).each { |fc| fc.material = mat }
        end
        @markers[name] = d
      end
    end
  end
end
