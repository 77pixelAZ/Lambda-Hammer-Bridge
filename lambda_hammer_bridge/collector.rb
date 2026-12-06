# encoding: UTF-8
# Percorre il modello SketchUp e costruisce la struttura dati per VmfWriter.

module Andrea
  module VmfExporter
    ATTR_DICT = 'andrea_vmf'.freeze

    # Valori predefiniti per alcune entità comuni.
    DEFAULT_KEYVALUES = {
      'light'      => { '_light' => '255 255 255 200' },
      'light_spot' => { '_light' => '255 255 255 400', '_inner_cone' => '30', '_cone' => '45' },
      'light_environment' => { '_light' => '255 255 255 200', '_ambient' => '150 150 180 20' }
    }.freeze

    # Testo "chiave=valore; chiave=valore" (o una per riga) -> Hash ordinato.
    def self.parse_keyvalues(s)
      h = {}
      s.to_s.split(/[;\n]/).each do |pair|
        k, v = pair.split('=', 2)
        next if k.nil? || v.nil? || k.strip.empty?
        h[k.strip] = v.strip
      end
      h
    end

    # Classe e proprietà effettive di un gruppo/componente, come verranno esportate:
    # [classname o nil, { chiave => valore }].
    # La classe viene dall'attributo dell'oggetto oppure dal nome "ENT.classe".
    # Proprietà: quelle salvate sull'oggetto (import VMF o "Imposta entità…");
    # se non ce ne sono, quelle standard della classe più quelle del componente della libreria.
    def self.entity_settings(e)
      cls = e.get_attribute(ATTR_DICT, 'classname').to_s.strip.downcase
      if cls.empty?
        names = [e.name.to_s]
        names << e.definition.name.to_s if e.is_a?(Sketchup::ComponentInstance)
        names.each do |raw|
          next unless raw.strip.sub(/#\d+\z/, '') =~ /\AENT[._](.+)\z/i
          cls = $1.downcase
          break
        end
      end
      return [nil, {}] if cls.empty?
      pairs = e.get_attribute(ATTR_DICT, 'kv_pairs')
      own = e.get_attribute(ATTR_DICT, 'keyvalues')
      kv = if pairs.is_a?(Array) && !pairs.empty?
             Hash[pairs.each_slice(2).to_a]
           elsif !own.nil?
             parse_keyvalues(own)
           else
             d = e.is_a?(Sketchup::ComponentInstance) ? e.definition.get_attribute(ATTR_DICT, 'keyvalues') : nil
             (DEFAULT_KEYVALUES[cls] || {}).merge(parse_keyvalues(d))
           end
      [cls, kv]
    end

    class Collector
      attr_reader :map, :warnings, :problems, :stats

      # opts: :scale, :default_material, :skyname, :include_hidden
      def initialize(model, opts)
        @model = model
        @opts = opts
        @scale = opts[:scale].to_f
        @eps = 0.01
        @warnings = []
        @problems = []  # oggetti di primo livello da selezionare
        @stats = { :brushes => 0, :entities => 0, :flipped => 0, :skipped => 0 }
        @visgroups = {}
        @groups = []
        @next_group_id = 0
        @map = { :skyname => opts[:skyname], :visgroups => [], :groups => @groups,
                 :solids => [], :entities => [] }
        @texture_writer = nil
      end

      # entities: elenco di entità SketchUp da esportare (radice del modello o selezione).
      def run(entities)
        loose = entities.grep(Sketchup::Face).size
        if loose > 0
          @warnings << VmfExporter.tr("#{loose} facce non raggruppate al livello principale sono state ignorate " \
                                      '(ogni brush deve essere un gruppo o un componente).',
                                      "#{loose} ungrouped faces at the top level were ignored " \
                                      '(every brush must be a group or a component).')
        end
        walk(entities, Geom::Transformation.new, nil, @map[:solids], nil, nil)
        @map[:camera] = camera_from_view
        @map[:visgroups] = @visgroups.values
        self
      end

      private

      def visible?(e)
        return true if @opts[:include_hidden]
        return false if e.hidden?
        layer = e.layer
        layer.nil? || layer.visible?
      end

      def container?(e)
        e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
      end

      def child_entities(e)
        e.is_a?(Sketchup::Group) ? e.entities : e.definition.entities
      end

      def display_name(e)
        n = e.name.to_s
        n = e.definition.name.to_s if n.empty? && e.is_a?(Sketchup::ComponentInstance)
        if n.empty?
          n = e.is_a?(Sketchup::Group) ? VmfExporter.tr('Gruppo senza nome', 'Unnamed group') :
                                         VmfExporter.tr('Componente senza nome', 'Unnamed component')
        end
        n
      end

      def clean_name(n)
        n.to_s.strip.sub(/#\d+\z/, '')
      end

      # Restituisce [:sky, nome] | [:entity, classname, keyvalues] | nil
      def entity_info(e)
        if e.get_attribute(ATTR_DICT, 'classname').to_s.strip.empty?
          names = [e.name.to_s]
          names << e.definition.name.to_s if e.is_a?(Sketchup::ComponentInstance)
          names.each { |raw| return [:sky, $1] if clean_name(raw) =~ /\ASKY[._](.+)\z/i }
        end
        cls, kv = VmfExporter.entity_settings(e)
        cls ? [:entity, cls, kv] : nil
      end

      def stored_connections(e)
        c = e.get_attribute(ATTR_DICT, 'connections')
        c.is_a?(Array) ? c.each_slice(2).to_a : []
      end

      def brush_entity?(classname, e)
        type = e.get_attribute(ATTR_DICT, 'type')
        return type == 'brush' if type
        classname =~ /\A(func_|trigger_)/ ? true : false
      end

      # Componente: il suo punto di origine. Gruppo (l'origine è spesso l'origine del
      # modello): il centro della base del suo ingombro.
      def entity_origin(e, t)
        return t.origin if e.is_a?(Sketchup::ComponentInstance)
        b = e.definition.bounds
        return t.origin if b.empty?
        t * Geom::Point3d.new(b.center.x, b.center.y, b.min.z)
      end

      def to_hammer(point)
        [point.x.to_f * @scale, point.y.to_f * @scale, point.z.to_f * @scale]
      end

      def visgroup_for(e)
        layer = e.layer
        return nil if layer.nil? || layer == @model.layers[0]
        vg = @visgroups[layer.name]
        unless vg
          c = layer.color
          vg = { :id => @visgroups.size + 1, :name => layer.name, :color => [c.red, c.green, c.blue] }
          @visgroups[layer.name] = vg
        end
        vg[:id]
      end

      def new_group(parent)
        @next_group_id += 1
        gid = 100_000 + @next_group_id # lontano dagli id di brush e facce
        @groups << { :id => gid, :parent => parent }
        gid
      end

      def walk(entities, tr, inherited_mat, target, hgroup, top)
        entities.each do |e|
          next unless container?(e)
          next unless visible?(e)

          t = tr * e.transformation
          mat = e.material || inherited_mat
          top_obj = top || e
          info = entity_info(e)

          if info && info[0] == :sky
            @map[:skyname] = info[1]
            next
          end

          if info && info[0] == :entity
            classname, kv = info[1], info[2]
            keyvalues = kv # i valori standard sono già inclusi da entity_settings
            check_keys(classname, keyvalues, e)
            if brush_entity?(classname, e)
              ent = { :classname => classname, :keyvalues => keyvalues, :solids => [],
                      :connections => stored_connections(e), :visgroup => visgroup_for(e) }
              @map[:entities] << ent
              before = @stats[:brushes]
              faces = child_entities(e).grep(Sketchup::Face)
              add_brush(e, faces, t, mat, ent[:solids], nil, top_obj) unless faces.empty?
              walk(child_entities(e), t, mat, ent[:solids], nil, top_obj)
              if @stats[:brushes] == before
                @warnings << VmfExporter.tr("Entità brush \"#{classname}\" (#{display_name(e)}) senza brush validi: ignorata.",
                                                "Brush entity \"#{classname}\" (#{display_name(e)}) has no valid brushes: ignored.")
                @map[:entities].pop
              else
                @stats[:entities] += 1
              end
            else
              @map[:entities] << { :classname => classname, :keyvalues => keyvalues,
                                   :origin => to_hammer(entity_origin(e, t)),
                                   :angles => point_angles(classname, t, e),
                                   :connections => stored_connections(e),
                                   :visgroup => visgroup_for(e) }
              @stats[:entities] += 1
            end
            next
          end

          ents = child_entities(e)
          faces = ents.grep(Sketchup::Face)
          sub_count = ents.count { |c| container?(c) && visible?(c) }
          parts = sub_count + (faces.empty? ? 0 : 1)
          gid = parts >= 2 ? new_group(hgroup) : hgroup

          add_brush(e, faces, t, mat, target, gid, top_obj) unless faces.empty?
          walk(ents, t, mat, target, gid, top_obj) if sub_count > 0
        end
      end

      def add_brush(inst, faces, t, inherited_mat, target, gid, top)
        label = display_name(inst)

        open_edges = faces.map(&:edges).flatten.uniq.count { |ed| ed.faces.size != 2 }
        if open_edges > 0
          problem(top, VmfExporter.tr("\"#{label}\": non è un solido chiuso (#{open_edges} spigoli aperti o condivisi da più di 2 facce).",
                                       "\"#{label}\": is not a closed solid (#{open_edges} open edges or edges shared by more than 2 faces)."))
          return
        end

        polys = faces.map { |fc| fc.outer_loop.vertices.map { |v| to_hammer(t * v.position) } }
        result = Geo.analyze_brush(polys, @eps)
        unless result[:errors].empty?
          problem(top, "\"#{label}\": #{result[:errors].join('; ')}.")
          return
        end
        @stats[:flipped] += result[:flipped]

        sides = result[:planes].map do |pl|
          face = faces[pl[:face_index]]
          material, uaxis, vaxis = texture_for(face, t, inherited_mat, pl[:normal])
          { :points => pl[:points], :material => material, :uaxis => uaxis, :vaxis => vaxis }
        end

        target << { :sides => sides, :group => gid, :visgroup => visgroup_for(inst),
                    :color => color_for(inst) }
        @stats[:brushes] += 1
      end

      # Chiavi che l'FGD della classe non prevede: Hammer di TF2 a 64 bit si chiude con
      # "Check for problems" se le trova. Le esporto comunque, ma avviso.
      def check_keys(classname, keyvalues, e)
        bad = Fgd.unknown_keys(classname, keyvalues)
        return if bad.empty?
        @warnings << VmfExporter.tr("\"#{display_name(e)}\" (#{classname}): chiavi non previste dall'FGD: #{bad.join(', ')}. " \
                                    'Controllale con Imposta entità: Hammer di TF2 (64 bit) può chiudersi con Check for problems.',
                                    "\"#{display_name(e)}\" (#{classname}): keys not defined in the FGD: #{bad.join(', ')}. " \
                                    'Check them with Set entity: TF2 Hammer (64-bit) can crash on Check for problems.')
      rescue StandardError
        nil
      end

      # "angles" solo per le classi che lo prevedono (es. non per "light").
      def point_angles(classname, t, e)
        ang = Geo.source_angles(t.xaxis.to_a, t.yaxis.to_a, t.zaxis.to_a)
        return ang if (Fgd.angles?(classname) rescue true)
        if ang.any? { |a| a.to_f.abs > 0.01 }
          @warnings << VmfExporter.tr("\"#{display_name(e)}\" (#{classname}): questa entità non ha orientamento, la rotazione è stata ignorata.",
                                       "\"#{display_name(e)}\" (#{classname}): this entity has no orientation, the rotation was ignored.")
        end
        nil
      end

      # Inquadratura attuale di SketchUp, come telecamera 3D di Hammer.
      def camera_from_view
        cam = @model.active_view.camera
        { :position => to_hammer(cam.eye), :look => to_hammer(cam.target) }
      rescue StandardError
        nil
      end

      def problem(top, msg)
        @warnings << msg
        @problems << top unless @problems.include?(top)
        @stats[:skipped] += 1
      end

      def color_for(inst)
        h = inst.entityID.hash.abs
        [80 + h % 150, 80 + (h / 150) % 150, 80 + (h / 22_500) % 150]
      end

      # Nome del materiale per Hammer: "concrete/concretewall01a".
      def vmf_material_name(m)
        return nil if m.nil?
        n = m.respond_to?(:display_name) ? m.display_name.to_s : m.name.to_s
        n = m.name.to_s if n.empty?
        n = n.strip.tr('\\', '/').sub(/\A\/+/, '').sub(/\Amaterials\//i, '').sub(/\.vmt\z/i, '')
        n.empty? ? nil : n.upcase
      end

      # Restituisce [materiale, uaxis, vaxis].
      def texture_for(face, t, inherited_mat, normal)
        m = face.material
        front = true
        if m.nil? && face.back_material
          m = face.back_material
          front = false
        end
        inherited = false
        if m.nil?
          m = inherited_mat
          inherited = true
        end

        name = vmf_material_name(m) || @opts[:default_material].to_s.upcase
        tex = m && m.texture

        if tex && !inherited
          axes = uv_axes(face, t, front, Library.texture_dims(m))
          return [name] + axes if axes
        end

        u, v = Geo.world_aligned_axes(normal)
        scale = 0.25
        dims = Library.texture_dims(m)
        if tex && dims && dims[0].to_i > 0
          scale = tex.width.to_f * @scale / dims[0].to_f
        end
        [name, [u, 0, scale], [v, 0, scale]]
      end

      # Allineamento della texture ricavato dalla mappatura UV di SketchUp.
      # dims: dimensioni della texture in texel di Source [larghezza, altezza]
      def uv_axes(face, t, front, dims)
        @texture_writer ||= Sketchup.create_texture_writer
        helper = face.get_UVHelper(front, !front, @texture_writer)
        local = face.outer_loop.vertices.map(&:position)
        tri = Geo.best_triangle_indices(local.map(&:to_a))
        return nil unless tri

        pts = []
        us = []
        vs = []
        tri.each do |i|
          p = local[i]
          uvq = front ? helper.get_front_UVQ(p) : helper.get_back_UVQ(p)
          q = uvq.z.to_f
          q = 1.0 if q.abs < 1e-12
          pts << to_hammer(t * p)
          us << uvq.x.to_f / q
          vs << uvq.y.to_f / q
        end

        au = Geo.solve_affine(pts, us)
        av = Geo.solve_affine(pts, vs)
        return nil unless au && av
        ua = Geo.hammer_axis(au, dims[0], false)
        va = Geo.hammer_axis(av, dims[1], true)
        return nil unless ua && va
        [ua, va]
      rescue StandardError
        nil
      end
    end
  end
end
