# encoding: UTF-8
# Autotest della parte matematica e del writer (non tocca il modello).
# Da Ruby Console: Andrea::VmfExporter::Tests.run

module Andrea
  module VmfExporter
    module Tests
      module_function

      def cube_faces(min, max, reverse_one = false)
        x0, y0, z0 = min
        x1, y1, z1 = max
        faces = [
          [[x0, y0, z0], [x0, y1, z0], [x1, y1, z0], [x1, y0, z0]], # sotto (normale -z)
          [[x0, y0, z1], [x1, y0, z1], [x1, y1, z1], [x0, y1, z1]], # sopra (+z)
          [[x0, y0, z0], [x1, y0, z0], [x1, y0, z1], [x0, y0, z1]], # -y
          [[x0, y1, z0], [x0, y1, z1], [x1, y1, z1], [x1, y1, z0]], # +y
          [[x0, y0, z0], [x0, y0, z1], [x0, y1, z1], [x0, y1, z0]], # -x
          [[x1, y0, z0], [x1, y1, z0], [x1, y1, z1], [x1, y0, z1]]  # +x
        ]
        faces[1] = faces[1].reverse if reverse_one
        faces
      end

      def run
        results = []
        check = lambda { |name, ok| results << [name, ok ? true : false] }
        g = Geo

        # 1. Cubo: 6 piani, normali verso l'esterno, ordine dei punti Hammer.
        r = g.analyze_brush(cube_faces([0, 0, 0], [64, 32, 16]))
        check.call('cubo valido', r[:errors].empty? && r[:planes].size == 6)
        winding_ok = r[:planes].all? do |pl|
          p1, p2, p3 = pl[:points]
          n = g.cross(g.sub(p3, p1), g.sub(p2, p1))
          g.dot(g.norm(n), pl[:normal]) > 0.999
        end
        check.call('ordine punti: (p3-p1)x(p2-p1) verso l\'esterno', winding_ok)
        center = [32, 16, 8]
        outward = r[:planes].all? { |pl| g.dot(pl[:normal], center) - pl[:dist] < 0 }
        check.call('il centro sta dietro a tutti i piani', outward)
        check.call('nessuna faccia invertita', r[:flipped] == 0)

        # 2. Faccia invertita corretta in automatico.
        r = g.analyze_brush(cube_faces([0, 0, 0], [10, 10, 10], true))
        check.call('faccia invertita corretta', r[:errors].empty? && r[:flipped] == 1)

        # 3. Faccia divisa in due parti complanari: un solo piano.
        f = cube_faces([0, 0, 0], [10, 10, 10])
        top = f.delete_at(1)
        f << [[0, 0, 10], [5, 0, 10], [5, 10, 10], [0, 10, 10]]
        f << [[5, 0, 10], [10, 0, 10], [10, 10, 10], [5, 10, 10]]
        r = g.analyze_brush(f)
        check.call('facce complanari unite', r[:errors].empty? && r[:planes].size == 6 && top)

        # 4. Prisma a forma di L (concavo): deve essere rifiutato.
        l = [[0, 0], [20, 0], [20, 10], [10, 10], [10, 20], [0, 20]]
        bottom = l.reverse.map { |x, y| [x, y, 0] }
        top_l = l.map { |x, y| [x, y, 10] }
        sides = l.each_index.map do |i|
          a = l[i]
          b = l[(i + 1) % l.size]
          [[a[0], a[1], 0], [b[0], b[1], 0], [b[0], b[1], 10], [a[0], a[1], 10]]
        end
        r = g.analyze_brush([bottom, top_l] + sides)
        check.call('forma a L rifiutata (non convessa)', !r[:errors].empty?)

        # 5. UV: texture 256 px che si ripete ogni 64 unità lungo X.
        pts = [[0, 0, 0], [64, 0, 0], [0, 64, 0]]
        au = g.solve_affine(pts, [0.0, 1.0, 0.0])
        av = g.solve_affine(pts, [0.0, 0.0, 1.0])
        ua = g.hammer_axis(au, 256, false)
        va = g.hammer_axis(av, 256, true)
        check.call('asse U = [1 0 0], scala 0.25',
                   (ua[1]).abs < 1e-6 && (ua[2] - 0.25).abs < 1e-6 && (ua[0][0] - 1).abs < 1e-6)
        check.call('asse V = [0 -1 0], scala 0.25',
                   (va[2] - 0.25).abs < 1e-6 && (va[0][1] + 1).abs < 1e-6)
        texel = lambda { |ax, p| g.dot(p, ax[0]) / ax[2] + ax[1] }
        check.call('punto a metà = texel 128', ((texel.call(ua, [32, 0, 0]) % 256) - 128).abs < 1e-6)

        # 6. Angoli delle entità.
        a = g.source_angles([0, 1, 0], [-1, 0, 0], [0, 0, 1])
        check.call('yaw 90°', (a[1] - 90).abs < 1e-6 && a[0].abs < 1e-6 && a[2].abs < 1e-6)
        a = g.source_angles([0, 0, -1], [0, 1, 0], [1, 0, 0])
        check.call('pitch 90° (guarda in basso)', (a[0] - 90).abs < 1e-6)

        # 7. Formattazione numeri.
        check.call('formato numeri', g.fmt(64.000001) == '64' && g.fmt(-0.00001) == '0' &&
                                     g.fmt(0.125) == '0.125' && g.fmt(-3.5) == '-3.5')

        # 8. Writer: struttura e parentesi bilanciate.
        r = g.analyze_brush(cube_faces([0, 0, 0], [64, 64, 64]))
        sides = r[:planes].map do |pl|
          u, v = g.world_aligned_axes(pl[:normal])
          { :points => pl[:points], :material => 'DEV/X', :uaxis => [u, 0, 0.25], :vaxis => [v, 0, 0.25] }
        end
        map = { :skyname => 'sky_test', :solids => [{ :sides => sides }],
                :entities => [{ :classname => 'light', :keyvalues => { '_light' => '255 255 255 200' },
                                :origin => [32, 32, 32], :angles => [0, 0, 0] }] }
        txt = VmfWriter.new.write(map)
        check.call('VMF: parentesi bilanciate', txt.count('{') == txt.count('}'))
        check.call('VMF: 6 side, 1 solid, 1 entità',
                   txt.scan(/^\t*side$/).size == 6 && txt.scan(/^\t*solid$/).size == 1 &&
                   txt.scan(/^entity$/).size == 1)
        check.call('VMF: skyname', txt.include?('"skyname" "sky_test"'))

        # 8b. Telecamera di Hammer.
        cam_txt = VmfWriter.new.write(map.merge(:camera => { :position => [1, 2, 3], :look => [4, 5, 6] }))
        check.call('VMF: telecamera attiva',
                   cam_txt.include?('"activecamera" "0"') && cam_txt.include?('"position" "[1 2 3]"') &&
                   cam_txt.include?('"look" "[4 5 6]"') && cam_txt.count('{') == cam_txt.count('}'))

        # 8c. FGD: chiavi ereditate, "angles" solo dove previsto.
        fgd_text = <<-'FGD'
@BaseClass = Angles [ angles(angle) : "Pitch Yaw Roll" : "0 0 0" ]
@BaseClass = Targetname [ targetname(target_source) : "Name" ]
@BaseClass color(180 10 180) = Light
[
  _light(color255) : "B" : "255 255 255 200" // commento ( ]
  style(Choices) : "Appearance" : 0 = [ 0 : "Normal" ]
]
@PointClass base(Targetname, Light) iconsprite("a[b]=c") = light : "x // y" [
  spawnflags(Flags) = [ 1 : "Dark" : 0 ]
  input TurnOn(void) : "On"
]
@PointClass base(Angles) = info_player_start [ ]
        FGD
        saved = Fgd.instance_variable_get(:@classes)
        Fgd.instance_variable_set(:@classes, Fgd.parse(fgd_text))
        check.call('FGD: chiavi ereditate e flag',
                   Fgd.key?('light', 'targetname') == true && Fgd.key?('light', '_light') == true &&
                   Fgd.key?('light', 'style') == true && Fgd.key?('light', 'normal') == false &&
                   Fgd.key?('light', 'spawnflags') == true && Fgd.key?('light', 'turnon') == false)
        check.call('FGD: angles solo dove previsto',
                   !Fgd.angles?('light') && Fgd.angles?('info_player_start') &&
                   Fgd.key?('classe_sconosciuta', 'x').nil? &&
                   Fgd.unknown_keys('light', { '_light' => '1', 'pippo' => '2' }) == ['pippo'])
        Fgd.instance_variable_set(:@classes, saved)

        # 9. Import: lettura del VMF appena scritto.
        root = VmfParser.parse("// commento\n" + txt)
        world = root.child('world')
        solid = world && world.child('solid')
        check.call('import: lettura world/solid/entity',
                   world && world['skyname'] == 'sky_test' && solid && solid.all('side').size == 6 &&
                   root.child('entity')['_light'] == '255 255 255 200')

        # 10. Import: ricostruzione del cubo dai piani.
        planes = solid.all('side').map { |s| g.plane_from_points(VmfParser.parse_plane(s['plane'])) }
        polys = g.brush_polygons(planes)
        verts = polys.map { |p, _| p }.flatten(1).map { |p| p.map { |c| c.round(3) } }.uniq
        check.call('import: cubo ricostruito (6 facce, 8 vertici)',
                   polys.size == 6 && polys.all? { |p, _| p.size == 4 } && verts.size == 8 &&
                   verts.all? { |v| v.all? { |c| c == 0 || c == 64 } })
        ccw = polys.all? do |p, i|
          n = g.cross(g.sub(p[1], p[0]), g.sub(p[2], p[0]))
          g.dot(n, planes[i][0]) > 0
        end
        check.call('import: facce orientate verso l\'esterno', ccw)

        # 11. Import: piano doppio e brush aperto.
        dup = planes + [planes[0]]
        check.call('import: piano ripetuto ignorato', g.brush_polygons(dup).size == 6)
        check.call('import: brush aperto scartato', g.brush_polygons(planes[0, 5]).empty?)

        # 12. Angoli: andata e ritorno.
        ok = [[0, 0, 0], [0, 90, 0], [30, 45, 0], [-20, 135, 10], [10, -60, -25]].all? do |ang|
          f, l, u = g.axes_from_angles(ang)
          back = g.source_angles(f, l, u)
          back.zip(ang).all? { |a, b| ((a - b + 180) % 360 - 180).abs < 1e-6 }
        end
        check.call('import: angoli andata e ritorno', ok)

        # 13. UV: andata e ritorno (SketchUp -> Hammer -> SketchUp).
        tri = [[0, 0, 0], [100, 20, 0], [10, 80, 0]]
        au = [[0.011, 0.004, 0], 0.3]
        av = [[-0.003, 0.009, 0], 0.7]
        ua = g.hammer_axis(au, 512, false)
        va = g.hammer_axis(av, 256, true)
        ok = tri.all? do |p|
          u, v = g.hammer_uv(p, ua, va, 512, 256)
          eu = g.dot(au[0], p) + au[1]
          ev = g.dot(av[0], p) + av[1]
          du = (u - eu) - (u - eu).round
          dv = (v - ev) - (v - ev).round
          du.abs < 1e-6 && dv.abs < 1e-6
        end
        check.call('import: UV andata e ritorno', ok)

        # 14. SMD: nomi materiali.
        w = SmdWriter
        check.call('SMD: nomi materiali',
                   w.material_name('Concrete/ConcreteWall01A') == 'concretewall01a' &&
                   w.material_name('[Legno chiaro]') == 'legno_chiaro' &&
                   w.material_name('') == 'default' && w.material_name('a' * 80).size == 63)

        # 15. SMD: struttura del file.
        box = w.box_triangles([0, 0, 0], [10, 20, 30])
        txt = w.smd(box)
        lines = txt.split("\r\n")
        check.call('SMD: struttura e CRLF',
                   lines.first == 'version 1' && lines.last == 'end' && txt.end_with?("end\r\n") &&
                   !txt.include?("\t") && lines.count('phys') == 12 &&
                   lines.include?('0 "root" -1') && txt.count("\n") == txt.count("\r"))

        # 16. SMD: triangoli della scatola orientati verso l'esterno (antiorari visti da fuori).
        center = [5, 10, 15]
        outward = box.all? do |t|
          p = t[:verts].map(&:first)
          n = g.cross(g.sub(p[1], p[0]), g.sub(p[2], p[0]))
          g.dot(n, g.sub(p[0], center)) > 0
        end
        check.call('SMD: collisione orientata verso l\'esterno', outward)

        # 17. Normali con scala non uniforme e specchiatura.
        n1 = g.transform_normal([[2, 0, 0], [0, 1, 0], [0, 0, 1]], g.norm([1, 1, 0]))
        n2 = g.transform_normal([[-1, 0, 0], [0, 1, 0], [0, 0, 1]], [1, 0, 0])
        check.call('normali: scala non uniforme',
                   (n1[0] - 1 / Math.sqrt(5)).abs < 1e-9 && (n1[1] - 2 / Math.sqrt(5)).abs < 1e-9)
        check.call('normali: specchiatura', (n2[0] + 1).abs < 1e-9 &&
                                             g.determinant([[-1, 0, 0], [0, 1, 0], [0, 0, 1]]) < 0)

        # 18. QC.
        qc = w.qc(:modelname => 'props/cassa', :name => 'cassa', :static => true, :collision => true, :concave => true)
        check.call('QC: comandi principali',
                   qc.include?('$modelname "props/cassa.mdl"') && qc.include?('$staticprop') &&
                   qc.include?('$cdmaterials "models/props/cassa/"') && qc.include?('$concave') &&
                   qc.include?('$collisionmodel "cassa_phys.smd"') && !qc.include?('$mass'))

        # 19. Libreria: decodifica DXT1 (blocco 4x4: rosso e blu).
        block = [0x00, 0xF8, 0x1F, 0x00].pack('C*') + [0b01000100].pack('C') * 4
        px = SourceFS::Vtf.dxt(block.unpack('C*'), 4, 4, :dxt1).unpack('C*')
        check.call('libreria: decodifica DXT1',
                   px[0, 4] == [255, 0, 0, 255] && px[4, 4] == [0, 0, 255, 255] && px.size == 64)

        # 20. Libreria: VTF minimale (BGR888 2x2, versione 7.2) letto correttamente.
        hdr = "VTF\0".b + [7, 2, 80].pack('VVV') + [2, 2, 0, 1, 0].pack('vvVvv') + "\0" * 4 +
              [0.0, 0.0, 0.0].pack('eee') + "\0" * 4 + [1.0].pack('e') + [3].pack('l<') + [1].pack('C') +
              [-1].pack('l<') + [0, 0].pack('CC') + [1].pack('v')
        hdr += "\0".b * (80 - hdr.bytesize)
        vtf = hdr + [255, 0, 0, 0, 255, 0, 0, 0, 255, 255, 255, 255].pack('C*')
        img = SourceFS::Vtf.decode(vtf)
        check.call('libreria: VTF BGR888',
                   img && img[:w] == 2 && img[:pixels].unpack('C*')[0, 8] == [0, 0, 255, 255, 0, 255, 0, 255])

        # 21. Libreria: PNG valido.
        png = SourceFS::Png.encode(([255, 0, 0, 255] * 4).pack('C*'), 2, 2)
        check.call('libreria: PNG', png.start_with?("\x89PNG".b) && png[12, 4] == 'IHDR' &&
                                    png[16, 8].unpack('NN') == [2, 2] && png.end_with?('IEND'.b + [0xAE426082].pack('N')))

        # 22. Libreria: archivio VPK minimale.
        tree = "vmt\0materials/test\0prova\0".b + [0, 0, 0x7fff, 0, 5, 0xffff].pack('VvvVVv') + "\0\0\0".b
        vpk = [0x55aa1234, 1, tree.bytesize].pack('VVV') + tree + 'ciao!'
        tmp = File.join(ENV['TEMP'] || '.', 'andrea_vmf_test_dir.vpk')
        File.open(tmp, 'wb') { |f| f.write(vpk) }
        v = SourceFS::Vpk.new(tmp)
        check.call('libreria: lettura VPK', v.read('materials/test/prova.vmt') == 'ciao!' &&
                                            v.entries.keys == ['materials/test/prova.vmt'])
        File.delete(tmp) rescue nil

        results
      end

      def run_with_report
        results = run
        failed = results.reject { |_, ok| ok }
        results.each { |name, ok| puts "[VMF test] #{ok ? 'OK  ' : 'FAIL'} #{name}" }
        msg = VmfExporter.tr('Test superati: ', 'Tests passed: ') + "#{results.size - failed.size}/#{results.size}"
        unless failed.empty?
          msg << VmfExporter.tr("\n\nFalliti:\n", "\n\nFailed:\n") + failed.map { |n, _| "• #{n}" }.join("\n")
        end
        UI.messagebox(msg)
        results
      rescue StandardError => e
        UI.messagebox(VmfExporter.tr('Errore negli autotest: ', 'Self-test error: ') + e.message)
        puts e.backtrace.join("\n")
      end
    end
  end
end
