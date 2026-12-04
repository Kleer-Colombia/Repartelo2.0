<template>
  <SafeBody tittle="Saldos Kleerers">
      <el-row>
        <el-col :span="20" :offset="2">
            <el-card class="box-card">
              <!-- Kleerers whose total balance is zero are hidden; this
                   switch shows them (e.g. to add the first record). -->
              <el-checkbox v-model="showZero" style="float: right;">Mostrar saldos en cero</el-checkbox>
              <el-tabs v-model="activeTab" style="margin-bottom: 30px;">
                <!-- lazy: cada pestaña crea su <saldos-detail> (y pide sus
                     datos) recién la primera vez que se abre, en vez de
                     pedir los saldos de todos los kleerers al entrar. -->
                <el-tab-pane lazy v-for="kleerer in visibleKleerers" :key="kleerer.name" v-bind:label="kleerer.name" v-bind:name="kleerer.name">
                  <saldos-detail v-bind:kleerer="kleerer" @saldo-added="loadKleerers"/>
                </el-tab-pane>
              </el-tabs>
            </el-card>
        </el-col>
      </el-row>
  </SafeBody>
</template>

<script>

  import SafeBody from '../base/SafeBody.vue'
  import SaldosDetail from './SaldosDetail.vue'
  import kleerersConnector from '../../model/kleerers_connector'

  export default {
    components: {
      SafeBody,
      SaldosDetail
    },
    data () {
      return {
        kleerers: [],
        activeTab: 'KleerCo',
        showZero: false
      }
    },
    computed: {
      visibleKleerers () {
        if (this.showZero) return this.kleerers
        return this.kleerers.filter(kleerer => Number(kleerer.saldo_total) !== 0)
      }
    },
    watch: {
      // Keep the selected tab among the visible ones.
      visibleKleerers (visible) {
        if (visible.length && !visible.some(kleerer => kleerer.name === this.activeTab)) {
          this.activeTab = visible[0].name
        }
      }
    },
    created: function () {
      this.loadKleerers()
    },
    methods: {
      loadKleerers () {
        kleerersConnector.getKleerers(this)
      }
    }
  }
  </script>
