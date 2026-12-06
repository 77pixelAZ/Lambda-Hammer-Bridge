# encoding: UTF-8
# Crea una piccola stanza chiusa di prova (misure in pollici = unità Hammer).

module Andrea
  module VmfExporter
    module SampleMap
      module_function

      def material(model, name, color)
        m = model.materials[name] || model.materials.add(name)
        m.color = color
        m
      end

      def box(ents, min, max, name, mat)
        g = ents.add_group
        g.name = name
        pts = [[min[0], min[1], min[2]], [max[0], min[1], min[2]],
               [max[0], max[1], min[2]], [min[0], max[1], min[2]]]
        face = g.entities.add_face(pts)
        face.reverse! if face.normal.z < 0 # normale verso l'alto: pushpull estrude in su
        face.pushpull(max[2] - min[2])
        g.material = mat
        g
      end

      def build(model)
        model.start_operation(VmfExporter.tr('Mappa di esempio VMF', 'VMF sample map'), true)
        ents = model.active_entities
        wall  = material(model, 'dev/dev_measurewall01a', [200, 160, 90])
        floor = material(model, 'dev/dev_measuregeneric01b', [150, 150, 150])
        crate = material(model, 'dev/dev_measurecrate02', [90, 140, 200])

        s = 512   # lato interno
        h = 256   # altezza interna
        w = 16    # spessore pareti
        room = ents.add_group
        room.name = VmfExporter.tr('Stanza', 'Room')
        r = room.entities
        box(r, [-w, -w, -w], [s + w, s + w, 0], VmfExporter.tr('Pavimento', 'Floor'), floor)
        box(r, [-w, -w, h], [s + w, s + w, h + w], VmfExporter.tr('Soffitto', 'Ceiling'), floor)
        box(r, [-w, -w, 0], [0, s + w, h], VmfExporter.tr('Parete ovest', 'West wall'), wall)
        box(r, [s, -w, 0], [s + w, s + w, h], VmfExporter.tr('Parete est', 'East wall'), wall)
        box(r, [0, -w, 0], [s, 0, h], VmfExporter.tr('Parete sud', 'South wall'), wall)
        box(r, [0, s, 0], [s, s + w, h], VmfExporter.tr('Parete nord', 'North wall'), wall)

        detail = ents.add_group
        detail.name = 'ENT.func_detail'
        box(detail.entities, [320, 320, 0], [384, 384, 64], VmfExporter.tr('Cassa', 'Crate'), crate)

        player = box(ents, [64, 64, 0], [96, 96, 72], 'ENT.info_player_start', nil)
        player.transform!(Geom::Transformation.rotation([80, 80, 0], Geom::Vector3d.new(0, 0, 1), 45.degrees))

        box(ents, [248, 248, 200], [264, 264, 216], 'ENT.light', nil)

        model.commit_operation
        UI.messagebox(VmfExporter.tr("Mappa di esempio creata.\nOra usa Extensions → Lambda Hammer Bridge → Esporta VMF…",
                                     "Sample map created.\nNow use Extensions → Lambda Hammer Bridge → Export VMF…"))
      end
    end
  end
end
