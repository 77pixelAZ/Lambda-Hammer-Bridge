# encoding: UTF-8
# Raccoglie la geometria SketchUp per l'export SMD (modelli / props).
#   - modello di riferimento: tutte le facce, triangolate, con normali (spigoli
#     ammorbiditi = superficie liscia), UV e materiali
#   - collisione: gruppi/componenti chiamati "PHYS..." / "...phys" / "collisione",
#     oppure la scatola di ingombro

module Andrea
  module VmfExporter
    class SmdCollector
      attr_reader :reference, :hulls, :warnings, :materials, :material_entities, :stats

      PHYS_NAME = /\A(phys|collision|collisione)(\b|_|\z)|_phys\z/i

      # opts: :include_hidden
      def initialize(model, opts)
        @model = model
        @opts = opts
        @reference = []
        @hulls = []
        @warnings = []
        @materials = {}          # nome SMD -> materiale SketchUp (o nil)
        @material_entities = {}  # nome SMD -> [entità, lato] per scrivere la texture
        @stats = { :faces => 0, :reversed => 0 }
      end

      # entities: entità da esportare; base: trasformazione verso lo spazio del modello
      def run(entities, base)
        walk(entities, base, nil, nil, false)
        if @stats[:reversed] > 0
          @warnings << VmfExporter.tr("#{@stats[:reversed]} facce hanno il colore solo sul retro: probabilmente sono " \
                                      'rovesciate e in gioco risulteranno invisibili (usa "Inverti facce").',
                                      "#{@stats[:reversed]} faces are painted only on the back: they are probably " \
                                      'reversed and will be invisible in game (use "Reverse Faces").')
        end
        self
      end

      def bounds
        pts = @reference.map { |t| t[:verts].map(&:first) }.flatten(1)
        return nil if pts.empty?
        [[0, 1, 2].map { |i| pts.map { |p| p[i] }.min }, [0, 1, 2].map { |i| pts.map { |p| p[i] }.max }]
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

      def phys?(e)
        names = [e.name.to_s]
        names << e.definition.name.to_s if e.is_a?(Sketchup::ComponentInstance)
        names.any? { |n| n.strip.sub(/#\d+\z/, '') =~ PHYS_NAME }
      end

      # owner: il gruppo/componente da cui arriva il materiale ereditato
      def walk(entities, tr, inherited, owner, in_phys)
        faces = entities.grep(Sketchup::Face).select { |f| visible?(f) }
        unless faces.empty?
          in_phys ? add_hull(faces, tr) : add_faces(faces, tr, inherited, owner)
        end
        entities.each do |e|
          next unless container?(e) && visible?(e)
          walk(child_entities(e), tr * e.transformation, e.material || inherited,
               e.material ? e : owner, in_phys || phys?(e))
        end
      end

      def matrix_cols(tr)
        m = tr.to_a
        [m[0, 3], m[4, 3], m[8, 3]]
      end

      # Gruppi di facce unite da spigoli ammorbiditi/smussati (stessa superficie liscia).
      def smooth_components(faces)
        set = {}
        faces.each { |f| set[f] = true }
        comp = {}
        id = 0
        faces.each do |f|
          next if comp[f]
          id += 1
          stack = [f]
          comp[f] = id
          until stack.empty?
            cur = stack.pop
            cur.edges.each do |ed|
              next unless ed.soft? || ed.smooth?
              ed.faces.each do |nb|
                next unless set[nb] && !comp[nb]
                comp[nb] = id
                stack << nb
              end
            end
          end
        end
        comp
      end

      def material_name_for(mat)
        return 'default' if mat.nil?
        raw = mat.respond_to?(:display_name) ? mat.display_name.to_s : mat.name.to_s
        raw = mat.name.to_s if raw.empty?
        name = SmdWriter.material_name(raw)
        prev = @materials[name]
        if prev && prev != mat
          @warnings << VmfExporter.tr("I materiali \"#{prev.display_name}\" e \"#{raw}\" diventano entrambi \"#{name}\" nell'SMD.",
                                      "The materials \"#{prev.display_name}\" and \"#{raw}\" both become \"#{name}\" in the SMD.")
        end
        @materials[name] ||= mat
        name
      end

      def add_faces(faces, tr, inherited, owner)
        cols = matrix_cols(tr)
        flip = Geo.determinant(cols) < 0
        comps = smooth_components(faces)

        # normali per vertice: somma (pesata per area) delle facce della stessa superficie liscia
        sums = {}
        faces.each do |f|
          n = f.normal.to_a
          a = f.area
          f.vertices.each do |v|
            k = [comps[f], v]
            sums[k] = Geo.add(sums[k] || [0, 0, 0], Geo.mul(n, a))
          end
        end

        faces.each do |f|
          @stats[:faces] += 1
          own = f.material
          back_only = own.nil? && f.back_material
          @stats[:reversed] += 1 if back_only && inherited.nil?
          mat = own || inherited || f.back_material
          use_back = own.nil? && inherited.nil? && !f.back_material.nil?
          name = material_name_for(mat)
          tex = mat && mat.texture
          if mat && !@material_entities[name]
            @material_entities[name] = own ? [f, true] : (use_back ? [f, false] : [owner, nil])
          end

          mesh = f.mesh(1 | 2 | 4)
          verts_of = f.vertices
          mesh.polygons.each do |poly|
            verts = poly.map do |idx|
              i = idx.abs
              pl = mesh.point_at(i)
              pos = (tr * pl).to_a
              vx = verts_of.min_by { |v| v.position.distance(pl) }
              nl = Geo.norm(sums[[comps[f], vx]] || f.normal.to_a) || f.normal.to_a
              nrm = Geo.transform_normal(cols, nl)
              uv = [0.0, 0.0]
              if tex
                uvq = use_back ? mesh.uv_at(i, false) : mesh.uv_at(i, true)
                q = uvq.z.to_f
                q = 1.0 if q.abs < 1e-12
                uv = [uvq.x.to_f / q, uvq.y.to_f / q]
                if own.nil? && !use_back
                  # materiale ereditato dal gruppo: SketchUp lo proietta in pollici
                  uv = [uv[0] / tex.width.to_f, uv[1] / tex.height.to_f] if uv_in_inches?(f, mesh, i, tex)
                end
              end
              [pos, nrm, uv]
            end
            verts.reverse! if flip
            @reference << { :material => name, :verts => verts }
          end
        end
      end

      # Con un materiale ereditato, uv_at restituisce coordinate in pollici:
      # le confrontiamo con la posizione per capirlo.
      def uv_in_inches?(face, mesh, i, tex)
        @uv_inches_cache ||= {}
        return @uv_inches_cache[face] if @uv_inches_cache.key?(face)
        pts = (1..mesh.count_points).map { |k| mesh.point_at(k) }
        uvs = (1..mesh.count_points).map { |k| mesh.uv_at(k, true) }
        span_pos = pts.map { |p| p.distance(pts[0]) }.max.to_f
        span_uv = uvs.map { |u| Math.hypot(u.x - uvs[0].x, u.y - uvs[0].y) }.max.to_f
        # se la UV "misura" quanto la geometria, è in pollici
        @uv_inches_cache[face] = span_pos > 0 && (span_uv / span_pos) > 0.5 && tex.width.to_f > 1.0
      end

      def add_hull(faces, tr)
        cols = matrix_cols(tr)
        flip = Geo.determinant(cols) < 0
        tris = []
        faces.each do |f|
          mesh = f.mesh(0)
          mesh.polygons.each do |poly|
            pts = poly.map { |idx| (tr * mesh.point_at(idx.abs)).to_a }
            pts.reverse! if flip
            tris << pts
          end
        end
        return if tris.empty?

        # controllo di convessità con la stessa logica dei brush
        polys = faces.map { |f| f.outer_loop.vertices.map { |v| (tr * v.position).to_a } }
        res = Geo.analyze_brush(polys, 0.01)
        unless res[:errors].empty?
          @warnings << VmfExporter.tr("Un oggetto di collisione #{res[:errors].first}: studiomdl userà il suo involucro convesso.",
                                      "A collision object #{res[:errors].first}: studiomdl will use its convex hull.")
        end

        # superficie completamente liscia: normali medie per posizione
        sums = {}
        tris.each do |t|
          n = Geo.cross(Geo.sub(t[1], t[0]), Geo.sub(t[2], t[0]))
          t.each do |p|
            k = p.map { |c| c.round(4) }
            sums[k] = Geo.add(sums[k] || [0, 0, 0], n)
          end
        end
        hull = tris.map do |t|
          { :material => 'phys',
            :verts => t.map { |p| [p, Geo.norm(sums[p.map { |c| c.round(4) }]) || [0, 0, 1], [0, 0]] } }
        end
        @hulls << hull
      end
    end
  end
end
