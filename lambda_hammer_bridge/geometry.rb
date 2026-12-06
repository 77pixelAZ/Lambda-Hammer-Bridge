# encoding: UTF-8
# Matematica pura (array di 3 numeri), senza dipendenze dalle API di SketchUp.
# Compatibile con Ruby 2.2 (SketchUp 2017).

module Andrea
  module VmfExporter
    module Geo
      module_function

      def sub(a, b);   [a[0] - b[0], a[1] - b[1], a[2] - b[2]]; end
      def add(a, b);   [a[0] + b[0], a[1] + b[1], a[2] + b[2]]; end
      def mul(a, s);   [a[0] * s, a[1] * s, a[2] * s]; end
      def dot(a, b);   a[0] * b[0] + a[1] * b[1] + a[2] * b[2]; end
      def len(a);      Math.sqrt(dot(a, a)); end

      def cross(a, b)
        [a[1] * b[2] - a[2] * b[1],
         a[2] * b[0] - a[0] * b[2],
         a[0] * b[1] - a[1] * b[0]]
      end

      def norm(a)
        l = len(a)
        l < 1e-12 ? nil : mul(a, 1.0 / l)
      end

      # Tre punti ben distribuiti (triangolo di area grande) da un poligono.
      # Restituisce [i1, i2, i3] (indici) oppure nil se i punti sono allineati.
      def best_triangle_indices(points)
        return nil if points.size < 3
        i1 = 0
        i2 = (1...points.size).max_by { |i| len(sub(points[i], points[i1])) }
        e = sub(points[i2], points[i1])
        i3 = (0...points.size).max_by { |i| len(cross(e, sub(points[i], points[i1]))) }
        area2 = len(cross(e, sub(points[i3], points[i1])))
        return nil if area2 < 1e-9
        [i1, i2, i3].sort # ordine crescente: conserva il verso del poligono
      end

      # Analizza un brush.
      #   faces: array di poligoni (ogni poligono = array di punti [x,y,z] in coordinate Hammer)
      #   eps:   tolleranza in unità Hammer
      # Restituisce un hash:
      #   :planes  => [{ :normal, :dist, :points => [p1,p2,p3] (ordine Hammer), :face_index }]
      #   :errors  => array di stringhe (vuoto se il brush è valido)
      #   :flipped => numero di facce con normale invertita corrette automaticamente
      def analyze_brush(faces, eps = 0.01)
        errors = []
        planes = []
        flipped = 0

        all_pts = faces.flatten(1).uniq

        faces.each_with_index do |poly, fi|
          tri = best_triangle_indices(poly)
          next if tri.nil? # faccia degenere: ignorata
          p1, p2, p3 = tri.map { |i| poly[i] }
          n = norm(cross(sub(p2, p1), sub(p3, p1)))
          next if n.nil?
          d = dot(n, p1)

          pos = 0
          neg = 0
          all_pts.each do |v|
            s = dot(n, v) - d
            if s > eps then pos += 1
            elsif s < -eps then neg += 1
            end
          end

          if pos > 0 && neg > 0
            errors << VmfExporter.tr('non è convesso (alcuni vertici stanno da entrambi i lati di una faccia)',
                                      'is not convex (some vertices lie on both sides of a face)')
            break
          end

          # La normale deve puntare verso l'esterno: tutti i vertici dietro al piano.
          if pos > 0
            n = mul(n, -1.0)
            d = -d
            flipped += 1
          end

          # Piani complanari (faccia divisa da spigoli interni): ne basta uno.
          dup = planes.any? { |pl| dot(pl[:normal], n) > 1.0 - 1e-6 && (pl[:dist] - d).abs < eps }
          next if dup

          # Ordine Hammer: (p3 - p1) x (p2 - p1) deve puntare verso l'esterno.
          c = cross(sub(p2, p1), sub(p3, p1))
          p2, p3 = p3, p2 if dot(c, n) > 0

          planes << { :normal => n, :dist => d, :points => [p1, p2, p3], :face_index => fi }
        end

        if errors.empty? && planes.size < 4
          errors << VmfExporter.tr("ha solo #{planes.size} piani distinti (ne servono almeno 4)",
                                  "has only #{planes.size} distinct planes (at least 4 are needed)")
        end

        { :planes => planes, :errors => errors.uniq, :flipped => flipped }
      end

      # Risolve la mappa affine val = a·P + b per 3 punti di una faccia.
      # Restituisce [a (vettore nel piano della faccia), b] oppure nil.
      def solve_affine(pts, vals)
        e1 = sub(pts[1], pts[0])
        e2 = sub(pts[2], pts[0])
        d1 = vals[1] - vals[0]
        d2 = vals[2] - vals[0]
        g11 = dot(e1, e1)
        g12 = dot(e1, e2)
        g22 = dot(e2, e2)
        det = g11 * g22 - g12 * g12
        return nil if det.abs < 1e-12
        alpha = (d1 * g22 - d2 * g12) / det
        beta  = (d2 * g11 - d1 * g12) / det
        a = add(mul(e1, alpha), mul(e2, beta))
        b = vals[0] - dot(a, pts[0])
        [a, b]
      end

      # Converte una mappa affine (coordinate UV di SketchUp, 0..1 per ripetizione)
      # nell'asse Hammer "[x y z shift] scale" per una texture di `size` pixel.
      # Hammer: texel = (P · asse) / scale + shift
      # flip = true per l'asse V (in SketchUp V va verso l'alto, in Source verso il basso).
      def hammer_axis(affine, size, flip)
        a, b = affine
        la = len(a)
        return nil if la < 1e-12 || size.to_f <= 0
        size = size.to_f
        if flip
          axis  = mul(a, -1.0 / la)
          shift = size * (1.0 - b)
        else
          axis  = mul(a, 1.0 / la)
          shift = size * b
        end
        scale = 1.0 / (size * la)
        shift %= size
        [axis, shift, scale]
      end

      # Allineamento "al mondo" in stile Hammer, usato quando non c'è una mappatura UV.
      def world_aligned_axes(n)
        ax = n[0].abs
        ay = n[1].abs
        az = n[2].abs
        if az >= ax && az >= ay
          [[1, 0, 0], [0, -1, 0]]
        elsif ax >= ay
          [[0, 1, 0], [0, 0, -1]]
        else
          [[1, 0, 0], [0, 0, -1]]
        end
      end

      # Angoli Source "pitch yaw roll" (gradi) dagli assi di un oggetto
      # (x = avanti, y = sinistra, z = su).
      def source_angles(xaxis, yaxis, zaxis)
        f = norm(xaxis) || [1, 0, 0]
        l = norm(yaxis) || [0, 1, 0]
        u = norm(zaxis) || [0, 0, 1]
        fz = [[f[2], 1.0].min, -1.0].max
        pitch = -Math.asin(fz)
        yaw   = Math.atan2(f[1], f[0])
        roll  = Math.atan2(l[2], u[2])
        [pitch, yaw, roll].map { |r| r * 180.0 / Math::PI }
      end

      # Formatta un numero per il VMF: interi senza decimali, al massimo 4 decimali.
      def fmt(x)
        r = x.to_f.round(4)
        r = 0.0 if r.abs < 1e-9
        if (r - r.round).abs < 1e-9
          r.round.to_s
        else
          ('%.4f' % r).sub(/0+\z/, '').sub(/\.\z/, '')
        end
      end
    end
  end
end
