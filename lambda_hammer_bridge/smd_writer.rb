# encoding: UTF-8
# Scrittura di file SMD (StudioModel Data), QC e VMT. Nessuna dipendenza da SketchUp.
#
# triangoli: [{ :material => 'nome', :verts => [[pos, normale, [u, v]], x3] }]

module Andrea
  module VmfExporter
    module SmdWriter
      module_function

      def num(x)
        r = x.to_f.round(6)
        r = 0.0 if r.abs < 1e-9
        format('%.6f', r)
      end

      # Nome materiale valido per SMD: niente percorso, niente spazi, max 63 caratteri.
      def material_name(name)
        n = name.to_s.tr('\\', '/').split('/').last.to_s
        n = n.sub(/\.(vmt|vtf|png|jpe?g|tga|bmp)\z/i, '').downcase
        n = n.gsub(/[^a-z0-9_\-]+/, '_').sub(/\A_+/, '').sub(/_+\z/, '')
        n = 'default' if n.empty?
        n[0, 63]
      end

      def smd(triangles)
        out = []
        out << 'version 1'
        out << 'nodes'
        out << '0 "root" -1'
        out << 'end'
        out << 'skeleton'
        out << 'time 0'
        out << '0 0.000000 0.000000 0.000000 0.000000 0.000000 0.000000'
        out << 'end'
        out << 'triangles'
        triangles.each do |tri|
          out << tri[:material]
          tri[:verts].each do |pos, nrm, uv|
            out << ['0', num(pos[0]), num(pos[1]), num(pos[2]),
                    num(nrm[0]), num(nrm[1]), num(nrm[2]),
                    num(uv[0]), num(uv[1])].join(' ')
          end
        end
        out << 'end'
        out.join("\r\n") + "\r\n"
      end

      # Scatola come triangoli (per la collisione), facce verso l'esterno, in senso antiorario.
      def box_triangles(min, max, material = 'phys')
        x0, y0, z0 = min
        x1, y1, z1 = max
        quads = [
          [[[x0, y0, z0], [x0, y1, z0], [x1, y1, z0], [x1, y0, z0]], [0, 0, -1]],
          [[[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], [0, 0, 1]],
          [[[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], [0, -1, 0]],
          [[[x0, y1, z0], [x0, y1, z1], [x1, y1, z1], [x1, y1, z0]], [0, 1, 0]],
          [[[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], [-1, 0, 0]],
          [[[x1, y0, z0], [x1, y1, z0], [x1, y1, z1], [x1, y0, z1]], [1, 0, 0]]
        ]
        center = [(x0 + x1) / 2.0, (y0 + y1) / 2.0, (z0 + z1) / 2.0]
        tris = []
        quads.each do |q, _|
          [[q[0], q[1], q[2]], [q[0], q[2], q[3]]].each do |t|
            # normali "lisce" (dal centro), come richiesto per i modelli di collisione
            verts = t.map { |p| [p, Geo.norm(Geo.sub(p, center)) || [0, 0, 1], [0, 0]] }
            tris << { :material => material, :verts => verts }
          end
        end
        tris
      end

      def qc(o)
        lines = []
        lines << "// Generato da Lambda Hammer Bridge (SketchUp)"
        lines << "$modelname \"#{o[:modelname]}.mdl\""
        lines << '$staticprop' if o[:static]
        lines << "$body \"body\" \"#{o[:name]}.smd\""
        lines << "$surfaceprop \"#{o[:surfaceprop] || 'default'}\""
        lines << "$cdmaterials \"models/#{o[:modelname]}/\""
        lines << "$sequence \"idle\" \"#{o[:name]}.smd\""
        if o[:collision]
          lines << "$collisionmodel \"#{o[:name]}_phys.smd\""
          lines << '{'
          lines << "\t$concave" if o[:concave]
          lines << "\t$mass #{o[:mass] || 50}" unless o[:static]
          lines << '}'
        end
        lines.join("\r\n") + "\r\n"
      end

      def vmt(modelname, material)
        "\"VertexLitGeneric\"\r\n{\r\n\t\"$basetexture\" \"models/#{modelname}/#{material}\"\r\n}\r\n"
      end
    end

    module Geo
      module_function

      # Trasforma una normale con la matrice 3x3 (colonne = assi) usando i cofattori
      # (inversa trasposta), corretta anche per scale non uniformi e specchiature.
      def transform_normal(cols, n)
        a, b, c = cols # colonne
        # cofattori = det * inversa trasposta: colonne = b x c, c x a, a x b
        r0 = cross(b, c)
        r1 = cross(c, a)
        r2 = cross(a, b)
        det = dot(a, r0)
        v = add(add(mul(r0, n[0]), mul(r1, n[1])), mul(r2, n[2]))
        v = mul(v, -1.0) if det < 0
        norm(v) || n
      end

      def determinant(cols)
        a, b, c = cols
        dot(a, cross(b, c))
      end
    end
  end
end
