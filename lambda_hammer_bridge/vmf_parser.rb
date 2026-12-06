# encoding: UTF-8
# Lettura di file VMF (formato KeyValues di Valve) e ricostruzione dei brush.
# Nessuna dipendenza dalle API di SketchUp.

module Andrea
  module VmfExporter
    # Un blocco KeyValues: nome, proprietà (in ordine, chiavi ripetibili) e blocchi figli.
    class KvNode
      attr_reader :name, :props, :children

      def initialize(name)
        @name = name
        @props = []
        @children = []
      end

      def [](key)
        k = key.downcase
        pair = @props.find { |p| p[0].downcase == k }
        pair && pair[1]
      end

      def child(name)
        n = name.downcase
        @children.find { |c| c.name.downcase == n }
      end

      def all(name)
        n = name.downcase
        @children.select { |c| c.name.downcase == n }
      end
    end

    module VmfParser
      module_function

      TOKEN = /"([^"]*)"|([{}])|\/\/[^\n]*|([^\s{}"]+)/

      def parse(text)
        tokens = []
        text.scan(TOKEN) do |quoted, brace, bare|
          if brace
            tokens << [:brace, brace]
          elsif quoted
            tokens << [:str, quoted]
          elsif bare
            tokens << [:str, bare]
          end
          # i commenti (//) non producono gruppi e vengono saltati
        end

        root = KvNode.new('root')
        stack = [root]
        i = 0
        while i < tokens.size
          type, val = tokens[i]
          if type == :brace
            stack.pop if val == '}' && stack.size > 1
            i += 1
            next
          end
          nxt = tokens[i + 1]
          if nxt && nxt[0] == :brace && nxt[1] == '{'
            node = KvNode.new(val)
            stack.last.children << node
            stack << node
            i += 2
          elsif nxt && nxt[0] == :str
            stack.last.props << [val, nxt[1]]
            i += 2
          else
            i += 1
          end
        end
        root
      end

      # "(x y z) (x y z) (x y z)" -> [[x,y,z], [x,y,z], [x,y,z]]
      def parse_plane(s)
        pts = s.to_s.scan(/\(([^)]*)\)/).map { |m| m[0].split.map(&:to_f) }
        return nil unless pts.size == 3 && pts.all? { |p| p.size == 3 }
        pts
      end

      # "[x y z shift] scale" -> [[x,y,z], shift, scale]
      def parse_axis(s)
        m = s.to_s.match(/\[\s*([^\]]*)\]\s*([-+0-9.eE]+)?/)
        return nil unless m
        nums = m[1].split.map(&:to_f)
        return nil unless nums.size >= 4
        scale = m[2] ? m[2].to_f : 0.25
        scale = 0.25 if scale.abs < 1e-9
        [nums[0, 3], nums[3], scale]
      end

      def parse_vec(s, default = nil)
        nums = s.to_s.split.map(&:to_f)
        nums.size >= 3 ? nums[0, 3] : default
      end
    end

    module Geo
      module_function

      # Piano Hammer da tre punti: normale verso l'esterno = (p3-p1) x (p2-p1).
      def plane_from_points(pts)
        p1, p2, p3 = pts
        n = norm(cross(sub(p3, p1), sub(p2, p1)))
        return nil unless n
        [n, dot(n, p1)]
      end

      # Taglia un poligono tenendo la parte dietro al piano (n·p <= d).
      def clip_polygon(poly, n, d, eps = 0.001)
        out = []
        return out if poly.empty?
        poly.each_index do |i|
          a = poly[i]
          b = poly[(i + 1) % poly.size]
          sa = dot(n, a) - d
          sb = dot(n, b) - d
          ina = sa <= eps
          inb = sb <= eps
          out << a if ina
          if ina != inb
            t = sa / (sa - sb)
            out << add(a, mul(sub(b, a), t))
          end
        end
        # rimuove punti doppi consecutivi
        clean = []
        out.each { |p| clean << p if clean.empty? || len(sub(p, clean.last)) > 1e-4 }
        clean.pop if clean.size > 1 && len(sub(clean.first, clean.last)) <= 1e-4
        clean
      end

      # Ricostruisce le facce di un brush dai suoi piani.
      # planes: [[normale, distanza], ...] (nil per piani non validi)
      # Restituisce [[poligono, indice_piano], ...]; i poligoni girano in senso
      # antiorario attorno alla normale esterna.
      def brush_polygons(planes, size = 65_536.0)
        result = []
        planes.each_with_index do |pl, i|
          next unless pl
          n, d = pl
          # piano già usato da un lato precedente: una sola faccia
          next if (0...i).any? { |j| planes[j] && dot(planes[j][0], n) > 1.0 - 1e-9 && (planes[j][1] - d).abs < 1e-6 }
          helper = n[2].abs < 0.9 ? [0, 0, 1] : [1, 0, 0]
          u = norm(cross(n, helper))
          v = cross(n, u)
          c = mul(n, d)
          poly = [add(c, add(mul(u, -size), mul(v, -size))),
                  add(c, add(mul(u, size), mul(v, -size))),
                  add(c, add(mul(u, size), mul(v, size))),
                  add(c, add(mul(u, -size), mul(v, size)))]
          planes.each_with_index do |other, j|
            next if j == i || other.nil?
            # stesso piano ripetuto: lo salta per non annullare la faccia
            next if dot(other[0], n) > 1.0 - 1e-9 && (other[1] - d).abs < 1e-6
            poly = clip_polygon(poly, other[0], other[1])
            break if poly.size < 3
          end
          next if poly.size < 3
          area = [0, 0, 0]
          (1...poly.size - 1).each { |k| area = add(area, cross(sub(poly[k], poly[0]), sub(poly[k + 1], poly[0]))) }
          next if len(area) < 1e-6
          result << [poly, i]
        end
        # Brush aperto (mancano piani): resterebbero vertici sul bordo del quadrato iniziale.
        limit = size * 0.5
        return [] if result.any? { |poly, _| poly.any? { |p| p.any? { |c| c.abs > limit } } }
        result
      end

      # Coordinate UV di SketchUp (1 = una ripetizione) di un punto Hammer,
      # dati gli assi del lato e la dimensione della texture in pixel.
      def hammer_uv(p, uaxis, vaxis, w, h)
        tu = dot(p, uaxis[0]) / uaxis[2] + uaxis[1]
        tv = dot(p, vaxis[0]) / vaxis[2] + vaxis[1]
        [tu / w.to_f, 1.0 - tv / h.to_f]
      end

      # Assi (avanti, sinistra, su) dagli angoli Source "pitch yaw roll" in gradi.
      def axes_from_angles(angles)
        p, y, r = angles.map { |a| a.to_f * Math::PI / 180.0 }
        sp = Math.sin(p)
        cp = Math.cos(p)
        sy = Math.sin(y)
        cy = Math.cos(y)
        sr = Math.sin(r)
        cr = Math.cos(r)
        forward = [cp * cy, cp * sy, -sp]
        left    = [sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, sr * cp]
        up      = [cr * sp * cy + sr * sy, cr * sp * sy - sr * cy, cr * cp]
        [forward, left, up]
      end
    end
  end
end
